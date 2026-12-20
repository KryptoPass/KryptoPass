//! KRunner D-Bus runner that forwards queries to a running KryptoPass.
//!
//! KRunner starts this service on demand and calls `org.kde.krunner1`. The
//! runner searches through `org.kryptopass.Vault.Items` and only ever asks
//! for a clipboard copy, which the vault owner approves and performs;
//! secrets never cross this process.
//!
//! Any process of the session can call a D-Bus service, so every call is
//! checked: the sender must run one of [`CALLERS`] (KRunner itself, or
//! plasmashell for Kickoff and Milou). Anything else gets no matches and
//! cannot trigger a copy.

use std::collections::HashMap;
use std::path::Path;

use kryptopass_bus::{BUS_NAME, Item, OBJECT_PATH};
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
const MAX_MATCHES: u32 = 20;

/// Executables allowed to query the runner, separated by `:`. Packagers whose
/// Plasma lives elsewhere set `KP_KRUNNER_CALLERS` when building.
const CALLERS: &str = match option_env!("KP_KRUNNER_CALLERS") {
    Some(callers) => callers,
    None => "/usr/bin/krunner:/usr/bin/plasmashell",
};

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
}

impl Runner {
    /// Whether the sender of this call runs an allowed executable. The PID is
    /// asked again at the end: had the process exited, its bus connection would
    /// be gone, so a recycled PID cannot pass for it.
    fn caller_allowed(&self, header: &Header<'_>) -> bool {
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
        let callers: Vec<&Path> = CALLERS.split(':').map(Path::new).collect();
        let allowed = runs_one_of(&source, &identity, &callers)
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
    fn search(&self, term: &str) -> Vec<Item> {
        let Ok(proxy) = self.items() else {
            return Vec::new();
        };
        match proxy.call::<_, _, Vec<Item>>("Search", &(term, MAX_MATCHES)) {
            Ok(items) => items,
            Err(error) => {
                eprintln!("kryptopass-krunner: search unavailable: {error}");
                Vec::new()
            }
        }
    }

    /// Asks the owner to copy; it may wait for the user's approval, so it
    /// runs apart from the served connection and reports the outcome with a
    /// desktop notification.
    fn copy(&self, id: String, field: &'static str, title: String) {
        let Ok(proxy) = self.items() else {
            return;
        };
        std::thread::spawn(
            move || match proxy.call::<_, _, ()>("Copy", &(id.as_str(), field)) {
                Ok(()) => notify(&copied_message(field, &title)),
                Err(error) => {
                    eprintln!("kryptopass-krunner: copy failed for {field}: {error}");
                    notify(&failure_message(&error, field, &title));
                }
            },
        );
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
        ACTIONS
            .iter()
            .map(|(id, _, text, icon)| ((*id).to_owned(), (*text).to_owned(), (*icon).to_owned()))
            .collect()
    }

    #[zbus(name = "Match")]
    fn match_query(&mut self, #[zbus(header)] header: Header<'_>, query: String) -> Vec<Match> {
        let Some(term) = search_term(&query) else {
            return Vec::new();
        };
        if !self.caller_allowed(&header) {
            return Vec::new();
        }
        if self.known.len() > 256 {
            self.known.clear();
        }
        let mut matches = Vec::new();
        for item in self.search(&term) {
            if item.fields.is_empty() {
                continue;
            }
            self.known.insert(item.id.clone(), item.clone());
            let exact = item.title.eq_ignore_ascii_case(&term);
            matches.push((
                format!("{MATCH_PREFIX}{}", item.id),
                item.title.clone(),
                "org.kryptopass.desktop".to_owned(),
                if exact { 100 } else { 10 },
                if exact { 1.0 } else { 0.8 },
                result_properties(&item),
            ));
        }
        matches
    }

    #[zbus(name = "Run")]
    fn run(&mut self, #[zbus(header)] header: Header<'_>, match_id: String, action_id: String) {
        let Some(id) = match_id.strip_prefix(MATCH_PREFIX) else {
            return;
        };
        if !self.caller_allowed(&header) {
            return;
        }
        let known = self.known.get(id);
        let title = known
            .map(|item| item.title.clone())
            .unwrap_or_else(|| "KryptoPass".to_owned());
        // KRunner sends an empty action for the default one (Enter): prefer
        // the password, or the first field the item actually has.
        let action = if action_id.is_empty() {
            known
                .and_then(|item| {
                    ACTIONS
                        .iter()
                        .find(|(_, field, _, _)| item.fields.iter().any(|known| known == field))
                        .map(|(id, _, _, _)| *id)
                })
                .unwrap_or("copy-password")
        } else {
            action_id.as_str()
        };
        let Some((_, field, _, _)) = ACTIONS.iter().find(|(known, _, _, _)| *known == action)
        else {
            eprintln!("kryptopass-krunner: ignored unknown action");
            return;
        };
        if known.is_some_and(|item| !item.fields.iter().any(|known| known == field)) {
            eprintln!("kryptopass-krunner: ignored action {action} for an item without {field}");
            return;
        }
        self.copy(id.to_owned(), field, title);
    }

    #[zbus(name = "Teardown")]
    fn teardown(&mut self) {}

    #[zbus(name = "SetActivationToken")]
    fn set_activation_token(&mut self, _token: String) {}
}

/// KRunner action IDs that apply to this item's fields.
fn available_actions(item: &Item) -> Vec<String> {
    ACTIONS
        .iter()
        .filter(|(_, field, _, _)| item.fields.iter().any(|known| known == field))
        .map(|(id, _, _, _)| (*id).to_owned())
        .collect()
}

/// Subtext and the per-match KRunner action list.
fn result_properties(item: &Item) -> HashMap<String, OwnedValue> {
    let mut properties = subtext(item);
    let actions = available_actions(item);
    if let Ok(value) = OwnedValue::try_from(Value::from(actions)) {
        properties.insert("actions".to_owned(), value);
    }
    properties
}

/// `user · domain`, or the app name when the item has neither.
fn subtext(item: &Item) -> HashMap<String, OwnedValue> {
    let text = [item.user.as_str(), item.domain.as_str()]
        .into_iter()
        .filter(|part| !part.is_empty())
        .collect::<Vec<_>>()
        .join(" · ");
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
    };
    let _connection = zbus::blocking::connection::Builder::session()?
        .name("org.kryptopass.krunner")?
        .serve_at("/runner", runner)?
        .build()?;
    loop {
        std::thread::park();
    }
}
