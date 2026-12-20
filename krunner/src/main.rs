//! KRunner D-Bus runner that forwards queries to a running KryptoPass.
//!
//! KRunner starts this service on demand and calls `org.kde.krunner1`. The
//! runner searches through `org.kryptopass.Vault.Items` and only ever asks
//! for a clipboard copy, which the vault owner approves and performs;
//! secrets never cross this process.
//!
//! Any process of the session can call a D-Bus service, so every call is
//! checked against the configurable allowed-program list (KRunner itself and
//! plasmashell by default). Anything else gets no matches and cannot trigger
//! a copy. Preferences live in [`kp_krunner::settings`] and are reloaded for
//! every request so changes in the desktop settings apply without a restart.

use std::collections::HashMap;
use std::path::Path;

use kp_krunner::icons::{CachedIcon, IconCache};
use kp_krunner::settings::{self, KRunnerSettings};
use kryptopass_bus::{BUS_NAME, Icon, Item, OBJECT_PATH};
use kryptopass_process::{Procfs, identify, is_still, runs_one_of};
use zbus::blocking::{Connection, Proxy};
use zbus::message::Header;
use zbus::names::BusName;
use zbus::zvariant::{OwnedValue, Value};

const ITEMS_INTERFACE: &str = "org.kryptopass.Vault.Items";
const NOTIFY_DEST: &str = "org.freedesktop.Notifications";
const NOTIFY_PATH: &str = "/org/freedesktop/Notifications";
const NOTIFY_INTERFACE: &str = "org.freedesktop.Notifications";
const MATCH_PREFIX: &str = "kryptopass:";
const TRIGGER: &str = "kp";

/// The actions offered for every match: id, field copied, tooltip and icon.
const ACTIONS: &[(&str, &str, &str, &str)] = &[
    (
        "copy-password",
        "password",
        "Copiar contraseña",
        "dialog-password",
    ),
    (
        "copy-username",
        "username",
        "Copiar usuario",
        "user-identity",
    ),
    ("copy-totp", "totp", "Copiar código TOTP", "chronometer"),
];

type Match = (
    String,
    String,
    String,
    i32,
    f64,
    HashMap<String, OwnedValue>,
);

struct Runner {
    /// A second connection, so calls to the app and to the bus never block the
    /// served one.
    client: Connection,
    /// Items seen in the last searches: title and available fields for Run.
    known: HashMap<String, Item>,
    /// Rasters already fetched, keyed by the owner's opaque icon key.
    icons: IconCache,
}

impl Runner {
    /// Whether the sender of this call runs an executable from the allowed
    /// list. The PID is asked again at the end: had the process exited, its
    /// bus connection would be gone, so a recycled PID cannot pass for it.
    fn caller_allowed(&self, header: &Header<'_>, settings: &KRunnerSettings) -> bool {
        let Some(sender) = header.sender() else {
            return false;
        };
        let Ok(bus) = zbus::blocking::fdo::DBusProxy::new(&self.client) else {
            return false;
        };
        let pid_of = || {
            bus.get_connection_credentials(BusName::from(sender.clone()))
                .ok()
                .and_then(|credentials| credentials.process_id())
        };
        let Some(pid) = pid_of() else {
            eprintln!("kryptopass-krunner: refused a call whose sender has no process ID");
            return false;
        };
        let source = Procfs;
        let Some(identity) = identify(&source, pid) else {
            eprintln!("kryptopass-krunner: refused a call from unreadable process {pid}");
            return false;
        };
        let callers: Vec<&Path> = settings
            .allowed_callers
            .iter()
            .map(|path| Path::new(path.as_str()))
            .collect();
        let allowed = !callers.is_empty()
            && runs_one_of(&source, &identity, &callers)
            && is_still(&source, &identity)
            && pid_of() == Some(pid);
        if !allowed {
            eprintln!(
                "kryptopass-krunner: refused a call from {} (pid {pid})",
                identity.exe.display()
            );
        }
        allowed
    }

    fn items(&self) -> zbus::Result<Proxy<'static>> {
        Proxy::new(&self.client, BUS_NAME, OBJECT_PATH, ITEMS_INTERFACE)
    }

    /// Items matching `term`; empty while the vault is locked or the app is
    /// not running.
    fn search(&self, term: &str, limit: u32) -> Result<Vec<Item>, zbus::Error> {
        let proxy = self.items()?;
        proxy.call::<_, _, Vec<Item>>("Search", &(term, limit))
    }

    fn fetch_icon(&self, id: &str) -> Option<CachedIcon> {
        let Ok(proxy) = self.items() else {
            return None;
        };
        match proxy.call::<_, _, Icon>("Icon", &(id,)) {
            Ok(icon) => CachedIcon::from_bus(icon),
            Err(error) => {
                eprintln!("kryptopass-krunner: icon unavailable: {error}");
                None
            }
        }
    }

    /// Match icon name and optional KRunner `icon-data` for an item.
    fn match_icon(&mut self, item: &Item) -> (String, Option<OwnedValue>) {
        const FALLBACK: &str = "org.kryptopass.desktop";
        if let Some(theme) = item.icon_key.strip_prefix("theme:")
            && !theme.is_empty()
            && theme.len() <= 128
            && theme
                .bytes()
                .all(|byte| byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'.' | b'_'))
        {
            return (theme.to_owned(), None);
        }
        if !item.icon_key.starts_with("raster:") {
            return (FALLBACK.to_owned(), None);
        }
        if let Some(cached) = self.icons.get(&item.icon_key) {
            return cached.match_icon(FALLBACK);
        }
        let Some(icon) = self.fetch_icon(&item.id) else {
            return (FALLBACK.to_owned(), None);
        };
        self.icons.insert(item.icon_key.clone(), icon.clone());
        icon.match_icon(FALLBACK)
    }

    /// Asks the owner to copy; it may wait for the user's approval, so it
    /// runs apart from the served connection and reports the outcome with a
    /// desktop notification when enabled.
    fn copy(&self, id: String, field: &'static str, title: String, notify_result: bool) {
        let Ok(proxy) = self.items() else {
            return;
        };
        std::thread::spawn(move || {
            let message = match proxy.call::<_, _, ()>("Copy", &(id.as_str(), field)) {
                Ok(()) => copied_message(field, &title),
                Err(error) => {
                    eprintln!("kryptopass-krunner: copy failed for {field}: {error}");
                    failure_message(&error, field, &title)
                }
            };
            if notify_result {
                notify(&message);
            }
        });
    }
}

/// Shows a desktop notification so the result is visible after KRunner hides.
fn notify(body: &str) {
    let Ok(connection) = Connection::session() else {
        return;
    };
    let Ok(proxy) = Proxy::new(&connection, NOTIFY_DEST, NOTIFY_PATH, NOTIFY_INTERFACE) else {
        return;
    };
    let actions: Vec<&str> = Vec::new();
    let hints: HashMap<String, OwnedValue> = HashMap::new();
    if let Err(error) = proxy.call::<_, _, u32>(
        "Notify",
        &(
            "KryptoPass",
            0_u32,
            "org.kryptopass.desktop",
            body,
            "",
            actions,
            hints,
            4000_i32,
        ),
    ) {
        eprintln!("kryptopass-krunner: notification failed: {error}");
    }
}

fn field_noun(field: &str) -> (&'static str, &'static str) {
    match field {
        "password" => ("la contraseña", "Contraseña"),
        "username" => ("el usuario", "Usuario"),
        "totp" => ("el código TOTP", "Código TOTP"),
        _ => ("el valor", "Valor"),
    }
}

fn copied_message(field: &str, title: &str) -> String {
    let (_, noun) = field_noun(field);
    let done = if field == "password" {
        "copiada"
    } else {
        "copiado"
    };
    format!("{noun} de {title} {done} al portapapeles")
}

fn failure_message(error: &zbus::Error, field: &str, title: &str) -> String {
    let (phrase, _) = field_noun(field);
    if let zbus::Error::MethodError(name, _, _) = error {
        match name.as_str() {
            "org.kryptopass.Error.Locked" => {
                return "La bóveda de KryptoPass está bloqueada; desbloquéala para copiar."
                    .to_owned();
            }
            "org.kryptopass.Error.Denied" => {
                return format!("No se copió {phrase} de {title}: aprobación denegada o caducada.");
            }
            _ => {}
        }
    }
    format!("No se pudo copiar {phrase} de {title}.")
}

#[zbus::interface(name = "org.kde.krunner1")]
impl Runner {
    #[zbus(name = "Actions")]
    fn actions(&self) -> Vec<(String, String, String)> {
        let settings = settings::load();
        if !settings.enabled {
            return Vec::new();
        }
        ACTIONS
            .iter()
            .filter(|(_, field, _, _)| action_enabled(&settings, field))
            .map(|(id, _, text, icon)| ((*id).to_owned(), (*text).to_owned(), (*icon).to_owned()))
            .collect()
    }

    #[zbus(name = "Match")]
    fn match_query(&mut self, #[zbus(header)] header: Header<'_>, query: String) -> Vec<Match> {
        let settings = settings::load();
        if !settings.enabled {
            self.known.clear();
            self.icons.clear();
            return Vec::new();
        }
        let Some(term) = search_term(&query) else {
            return Vec::new();
        };
        if term.is_empty() && !settings.show_all_on_empty_query {
            return Vec::new();
        }
        if !self.caller_allowed(&header, &settings) {
            return Vec::new();
        }
        if self.known.len() > 256 {
            self.known.clear();
        }
        let limit = settings.max_results;
        let items = match self.search(&term, limit) {
            Ok(items) => items,
            Err(error) => {
                eprintln!("kryptopass-krunner: search unavailable: {error}");
                self.known.clear();
                self.icons.clear();
                return Vec::new();
            }
        };
        let mut matches = Vec::new();
        for item in items {
            if item.fields.is_empty() {
                continue;
            }
            if matches.len() >= limit as usize {
                break;
            }
            let (icon_name, icon_data) = self.match_icon(&item);
            self.known.insert(item.id.clone(), item.clone());
            let exact = item.title.eq_ignore_ascii_case(&term);
            matches.push((
                format!("{MATCH_PREFIX}{}", item.id),
                item.title.clone(),
                icon_name,
                settings.category_relevance,
                if exact { 1.0 } else { 0.9 },
                result_properties(&item, &settings, icon_data),
            ));
        }
        matches
    }

    #[zbus(name = "Run")]
    fn run(&mut self, #[zbus(header)] header: Header<'_>, match_id: String, action_id: String) {
        let settings = settings::load();
        if !settings.enabled {
            self.known.clear();
            self.icons.clear();
            return;
        }
        let Some(id) = match_id.strip_prefix(MATCH_PREFIX) else {
            return;
        };
        if !self.caller_allowed(&header, &settings) {
            return;
        }
        let known = self.known.get(id);
        let title = known
            .map(|item| item.title.clone())
            .unwrap_or_else(|| "KryptoPass".to_owned());
        // KRunner sends an empty action for the default one (Enter): prefer
        // the password, or the first allowed field the item actually has.
        let action = if action_id.is_empty() {
            known
                .and_then(|item| {
                    ACTIONS
                        .iter()
                        .find(|(_, field, _, _)| {
                            action_enabled(&settings, field)
                                && item.fields.iter().any(|known| known == field)
                        })
                        .map(|(id, _, _, _)| *id)
                })
                .unwrap_or("copy-password")
        } else {
            action_id.as_str()
        };
        let Some((_, field, _, _)) = ACTIONS
            .iter()
            .find(|(known, field, _, _)| *known == action && action_enabled(&settings, field))
        else {
            eprintln!("kryptopass-krunner: ignored disabled or unknown action");
            return;
        };
        if known.is_some_and(|item| !item.fields.iter().any(|known| known == field)) {
            eprintln!("kryptopass-krunner: ignored action {action} for an item without {field}");
            return;
        }
        self.copy(id.to_owned(), field, title, settings.notify_on_copy);
    }

    #[zbus(name = "Teardown")]
    fn teardown(&mut self) {}

    #[zbus(name = "SetActivationToken")]
    fn set_activation_token(&mut self, _token: String) {}
}

/// Whether the action that copies `field` is enabled in the settings.
fn action_enabled(settings: &KRunnerSettings, field: &str) -> bool {
    settings.actions.allows(field)
}

/// KRunner action IDs that apply to this item's fields and are enabled.
fn available_actions(item: &Item, settings: &KRunnerSettings) -> Vec<String> {
    ACTIONS
        .iter()
        .filter(|(_, field, _, _)| {
            action_enabled(settings, field) && item.fields.iter().any(|known| known == field)
        })
        .map(|(id, _, _, _)| (*id).to_owned())
        .collect()
}

/// Subtext, the per-match KRunner action list and the optional raster icon.
fn result_properties(
    item: &Item,
    settings: &KRunnerSettings,
    icon_data: Option<OwnedValue>,
) -> HashMap<String, OwnedValue> {
    let mut properties = subtext(item, settings.show_details);
    let actions = available_actions(item, settings);
    if let Ok(value) = OwnedValue::try_from(Value::from(actions)) {
        properties.insert("actions".to_owned(), value);
    }
    if let Some(data) = icon_data {
        properties.insert("icon-data".to_owned(), data);
    }
    properties
}

/// `user · domain`, or just the app name when details are hidden or absent.
fn subtext(item: &Item, show_details: bool) -> HashMap<String, OwnedValue> {
    let text = if show_details {
        [item.user.as_str(), item.domain.as_str()]
            .into_iter()
            .filter(|part| !part.is_empty())
            .collect::<Vec<_>>()
            .join(" · ")
    } else {
        String::new()
    };
    let text = if text.is_empty() {
        "KryptoPass".to_owned()
    } else {
        text
    };
    let mut properties = HashMap::new();
    if let Ok(value) = OwnedValue::try_from(Value::from(text)) {
        properties.insert("subtext".to_owned(), value);
    }
    properties
}

/// Strips the `kp` trigger; `None` tells KRunner to ignore the query.
fn search_term(query: &str) -> Option<String> {
    let query = query.trim();
    if query.len() < TRIGGER.len() {
        return None;
    }
    let head = query.get(..TRIGGER.len())?;
    if !head.eq_ignore_ascii_case(TRIGGER) {
        return None;
    }
    let rest = &query[TRIGGER.len()..];
    if rest.is_empty() {
        return Some(String::new());
    }
    if !rest.chars().next()?.is_whitespace() {
        return None;
    }
    Some(rest.trim().to_owned())
}

fn main() -> anyhow::Result<()> {
    let runner = Runner {
        client: Connection::session()?,
        known: HashMap::new(),
        icons: IconCache::default(),
    };
    let _connection = zbus::blocking::connection::Builder::session()?
        .name("org.kryptopass.krunner")?
        .serve_at("/runner", runner)?
        .build()?;
    loop {
        std::thread::park();
    }
}
