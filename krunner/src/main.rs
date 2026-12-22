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
use std::sync::Arc;
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::{Duration, Instant};

use kp_krunner::icons::{CachedIcon, IconCache};
use kp_krunner::settings::{self, KRunnerSettings};
use kryptopass_bus::{BUS_NAME, Icon, Item, OBJECT_PATH, SearchOptions};
use kryptopass_process::{Procfs, identify, is_still, runs_one_of};
use zbus::blocking::{Connection, Proxy};
use zbus::message::Header;
use zbus::names::BusName;
use zbus::zvariant::{OwnedValue, Value};

const ITEMS_INTERFACE: &str = "org.kryptopass.Vault.Items";
const SESSION_INTERFACE: &str = "org.kryptopass.Vault.Session";
const WINDOW_INTERFACE: &str = "org.kryptopass.Vault.Window";
const LOCKED_ERROR: &str = "org.kryptopass.Error.Locked";
const NOTIFY_DEST: &str = "org.freedesktop.Notifications";
const NOTIFY_PATH: &str = "/org/freedesktop/Notifications";
const NOTIFY_INTERFACE: &str = "org.freedesktop.Notifications";
const MATCH_PREFIX: &str = "kryptopass:";
/// The result offered while the vault is locked; it opens the unlock screen.
const UNLOCK_MATCH: &str = "unlock";
const UNLOCK_TITLE: &str = "Desbloquear KryptoPass";
const UNLOCK_SUBTEXT: &str = "La bóveda está bloqueada";
const UNLOCK_ICON: &str = "object-locked";
const TRIGGER: &str = "kp";
/// Enough to choose from without scrolling.
const RESULTS: u32 = 8;
const KRUNNER_DEST: &str = "org.kde.krunner";
const KRUNNER_PATH: &str = "/App";
const KRUNNER_INTERFACE: &str = "org.kde.krunner.App";
/// This runner's plugin name, from its `.desktop` file.
const RUNNER_ID: &str = "kryptopass";
/// How long a search waits for the vault to open.
const RESUME_TIMEOUT: Duration = Duration::from_secs(120);
const RESUME_INTERVAL: Duration = Duration::from_millis(200);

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
    (
        "copy-totp",
        "totp",
        "Copiar código de verificación",
        "chronometer",
    ),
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
    /// Focus token KRunner sends just before Run, for the window it causes.
    activation_token: Option<String>,
    /// The last search refused because the vault was locked, as typed. Only in
    /// memory; shown again once the user unlocks from here.
    locked_query: Option<String>,
    /// Counts unlock requests, so only the newest one brings its search back.
    unlock_requests: Arc<AtomicU64>,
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

    /// Items with something to copy that match `term`, best first.
    fn search(&self, term: &str) -> Result<Vec<Item>, zbus::Error> {
        let proxy = self.items()?;
        let options = SearchOptions {
            limit: RESULTS,
            copyable: true,
            folders: true,
            kinds: true,
        };
        proxy.call::<_, _, Vec<Item>>("Search", &(term, options))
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

    /// Asks the owner to show its unlock screen and, once the vault opens,
    /// brings KRunner back with the search that was waiting. Nothing is copied:
    /// the user has not seen the results yet.
    fn request_unlock(&mut self) {
        let token = self.activation_token.take();
        let client = self.client.clone();
        let query = self.locked_query.take();
        let requests = self.unlock_requests.clone();
        let request = requests.fetch_add(1, Ordering::Relaxed) + 1;
        std::thread::spawn(move || {
            offer_activation_token(&client, token);
            let shown = Proxy::new(&client, BUS_NAME, OBJECT_PATH, SESSION_INTERFACE)
                .and_then(|proxy| proxy.call::<_, _, ()>("RequestUnlock", &()));
            match shown {
                Ok(()) => eprintln!("kryptopass-krunner: unlock screen requested"),
                Err(error) => {
                    eprintln!("kryptopass-krunner: unlock not requested: {error}");
                    return;
                }
            }
            let Some(query) = query else {
                return;
            };
            let newest = || requests.load(Ordering::Relaxed) == request;
            if wait_for_unlock(&client, newest) {
                resume_search(&client, &query);
            }
        });
    }

    /// Asks the owner to copy; it may wait for the user's approval, so it
    /// runs apart from the served connection and reports the outcome with a
    /// desktop notification when enabled.
    fn copy(&mut self, id: String, field: &'static str, title: String, notify_result: bool) {
        let token = self.activation_token.take();
        let client = self.client.clone();
        let Ok(proxy) = self.items() else {
            return;
        };
        std::thread::spawn(move || {
            offer_activation_token(&client, token);
            let message = match proxy.call::<_, _, ()>("Copy", &(id.as_str(), field)) {
                Ok(()) => copied_message(field, &title, clipboard_seconds(&proxy)),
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

/// Hands KRunner's focus token to the owner before the call that may open a
/// window there. Without it Wayland may leave that window in the background.
fn offer_activation_token(client: &Connection, token: Option<String>) {
    let Some(token) = token else {
        eprintln!("kryptopass-krunner: no activation token from KRunner");
        return;
    };
    let sent = Proxy::new(client, BUS_NAME, OBJECT_PATH, WINDOW_INTERFACE)
        .and_then(|proxy| proxy.call::<_, _, ()>("SetActivationToken", &(token,)));
    if let Err(error) = sent {
        eprintln!("kryptopass-krunner: activation token not delivered: {error}");
    }
}

/// Whether the vault opened in time. The proxy caches `Locked` and follows its
/// changes, so asking again does not go through the bus.
fn wait_for_unlock(client: &Connection, newest: impl Fn() -> bool) -> bool {
    let Ok(session) = Proxy::new(client, BUS_NAME, OBJECT_PATH, SESSION_INTERFACE) else {
        return false;
    };
    let started = Instant::now();
    while newest() && started.elapsed() < RESUME_TIMEOUT {
        match session.get_property::<bool>("Locked") {
            Ok(false) => return true,
            Ok(true) => std::thread::sleep(RESUME_INTERVAL),
            Err(error) => {
                eprintln!("kryptopass-krunner: lock state unavailable: {error}");
                return false;
            }
        }
    }
    eprintln!("kryptopass-krunner: search dropped, the vault stayed locked");
    false
}

/// Opens KRunner with `query`, in the mode it was typed in.
fn resume_search(client: &Connection, query: &str) {
    let shown =
        Proxy::new(client, KRUNNER_DEST, KRUNNER_PATH, KRUNNER_INTERFACE).and_then(|proxy| {
            if has_trigger(query) {
                proxy.call::<_, _, ()>("query", &(query,))
            } else {
                proxy.call::<_, _, ()>("querySingleRunner", &(RUNNER_ID, query))
            }
        });
    match shown {
        Ok(()) => eprintln!("kryptopass-krunner: search shown again after unlocking"),
        Err(error) => eprintln!("kryptopass-krunner: search not shown again: {error}"),
    }
}

/// Seconds until the owner clears what it copied; `None` if it does not.
fn clipboard_seconds(items: &Proxy<'_>) -> Option<u32> {
    match items.call::<_, _, u32>("ClipboardSeconds", &()) {
        Ok(seconds) => (seconds > 0).then_some(seconds),
        Err(error) => {
            eprintln!("kryptopass-krunner: clipboard time unavailable: {error}");
            None
        }
    }
}

fn is_locked(error: &zbus::Error) -> bool {
    matches!(error, zbus::Error::MethodError(name, _, _) if name.as_str() == LOCKED_ERROR)
}

/// The single result shown while the vault is locked.
fn unlock_match(category_relevance: i32) -> Match {
    let mut properties = HashMap::new();
    if let Ok(value) = OwnedValue::try_from(Value::from(UNLOCK_SUBTEXT)) {
        properties.insert("subtext".to_owned(), value);
    }
    // An empty list hides the copy actions.
    if let Ok(value) = OwnedValue::try_from(Value::from(Vec::<String>::new())) {
        properties.insert("actions".to_owned(), value);
    }
    (
        UNLOCK_MATCH.to_owned(),
        UNLOCK_TITLE.to_owned(),
        UNLOCK_ICON.to_owned(),
        category_relevance,
        1.0,
        properties,
    )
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
        "totp" => ("el código de verificación", "Código de verificación"),
        _ => ("el valor", "Valor"),
    }
}

fn copied_message(field: &str, title: &str, clears_after: Option<u32>) -> String {
    let (_, noun) = field_noun(field);
    let done = if field == "password" {
        "copiada"
    } else {
        "copiado"
    };
    match clears_after {
        Some(seconds) => format!("{noun} de {title} {done}. Se borrará en {seconds} s."),
        None => format!("{noun} de {title} {done}"),
    }
}

fn failure_message(error: &zbus::Error, field: &str, title: &str) -> String {
    let (phrase, _) = field_noun(field);
    if let zbus::Error::MethodError(name, _, _) = error {
        match name.as_str() {
            LOCKED_ERROR => {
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
        if !self.caller_allowed(&header, &settings) {
            return Vec::new();
        }
        if self.known.len() > 256 {
            self.known.clear();
        }
        let items = match self.search(term) {
            Ok(items) => items,
            Err(error) => {
                eprintln!("kryptopass-krunner: search unavailable: {error}");
                self.known.clear();
                self.icons.clear();
                if is_locked(&error) {
                    self.locked_query = Some(query);
                    return vec![unlock_match(settings.category_relevance)];
                }
                return Vec::new();
            }
        };
        self.locked_query = None;
        let labels = row_labels(&items, settings.show_details);
        let mut matches = Vec::new();
        for (position, (item, label)) in items.into_iter().zip(labels).enumerate() {
            let (icon_name, icon_data) = self.match_icon(&item);
            self.known.insert(item.id.clone(), item.clone());
            // KRunner sorts by relevance: a descending one keeps the owner's
            // order.
            let relevance = 1.0 - position as f64 * 0.01;
            matches.push((
                format!("{MATCH_PREFIX}{}", item.id),
                label,
                icon_name,
                settings.category_relevance,
                relevance,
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
        if !self.caller_allowed(&header, &settings) {
            return;
        }
        if match_id == UNLOCK_MATCH {
            self.request_unlock();
            return;
        }
        let Some(id) = match_id.strip_prefix(MATCH_PREFIX) else {
            return;
        };
        let known = self.known.get(id);
        let title = known
            .map(|item| item.title.clone())
            .unwrap_or_else(|| "KryptoPass".to_owned());
        // KRunner sends an empty action for the default one (Enter).
        let action = if action_id.is_empty() {
            known
                .and_then(|item| default_action(&item.fields, &settings))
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
    fn set_activation_token(&mut self, token: String) {
        self.activation_token = Some(token).filter(|token| !token.is_empty());
    }
}

/// Whether the action that copies `field` is enabled in the settings.
fn action_enabled(settings: &KRunnerSettings, field: &str) -> bool {
    settings.actions.allows(field)
}

/// What Enter does: the chosen field, or the first allowed one the item has.
fn default_action(fields: &[String], settings: &KRunnerSettings) -> Option<&'static str> {
    let offered = |field: &str| {
        action_enabled(settings, field) && fields.iter().any(|known| known.as_str() == field)
    };
    let chosen = settings.enter_copies.name();
    ACTIONS
        .iter()
        .find(|(_, field, _, _)| *field == chosen && offered(field))
        .or_else(|| ACTIONS.iter().find(|(_, field, _, _)| offered(field)))
        .map(|(id, _, _, _)| *id)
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

/// The text of each row. KRunner shows the subtext only on the selected row,
/// so the user goes here; rows still equal add the address and the folder.
fn row_labels(items: &[Item], show_details: bool) -> Vec<String> {
    let mut labels: Vec<String> = items.iter().map(|item| item.title.clone()).collect();
    if !show_details {
        return labels;
    }
    for (label, item) in labels.iter_mut().zip(items) {
        append_detail(label, &item.user);
    }
    let details: [fn(&Item) -> &str; 2] = [|item| &item.domain, |item| &item.folder];
    for detail in details {
        let mut seen: HashMap<String, usize> = HashMap::new();
        for label in &labels {
            *seen.entry(label.clone()).or_default() += 1;
        }
        for (label, item) in labels.iter_mut().zip(items) {
            if seen.get(label.as_str()).is_some_and(|count| *count > 1) {
                append_detail(label, detail(item));
            }
        }
    }
    labels
}

fn append_detail(label: &mut String, detail: &str) {
    if !detail.is_empty() && label != detail {
        label.push_str(" · ");
        label.push_str(detail);
    }
}

/// `domain · folder`, or just the app name when details are hidden or absent.
fn subtext(item: &Item, show_details: bool) -> HashMap<String, OwnedValue> {
    let text = if show_details {
        [item.domain.as_str(), item.folder.as_str()]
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

/// The text to search, without the `kp` trigger; `None` for an empty query.
///
/// The `.desktop` regex makes KRunner send only queries that start with `kp`,
/// except when it was opened for this runner alone (`krunner --runner
/// kryptopass`). There the trigger is not needed, so other text is searched as is.
fn search_term(query: &str) -> Option<&str> {
    let query = query.trim();
    if query.is_empty() {
        return None;
    }
    if !has_trigger(query) {
        return Some(query);
    }
    Some(
        query
            .split_once(char::is_whitespace)
            .map_or("", |(_, rest)| rest.trim()),
    )
}

/// Whether the first word of `query` is the `kp` trigger.
fn has_trigger(query: &str) -> bool {
    query
        .split_whitespace()
        .next()
        .is_some_and(|word| word.eq_ignore_ascii_case(TRIGGER))
}

fn main() -> anyhow::Result<()> {
    let runner = Runner {
        client: Connection::session()?,
        known: HashMap::new(),
        icons: IconCache::default(),
        activation_token: None,
        locked_query: None,
        unlock_requests: Arc::default(),
    };
    let _connection = zbus::blocking::connection::Builder::session()?
        .name("org.kryptopass.krunner")?
        .serve_at("/runner", runner)?
        .build()?;
    loop {
        std::thread::park();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use kp_krunner::settings::Field;

    fn fields(names: &[&str]) -> Vec<String> {
        names.iter().map(|name| (*name).to_owned()).collect()
    }

    #[test]
    fn enter_copies_the_chosen_field_or_the_first_available() {
        let mut settings = KRunnerSettings {
            enter_copies: Field::Totp,
            ..KRunnerSettings::default()
        };
        let all = fields(&["password", "username", "totp"]);
        assert_eq!(default_action(&all, &settings), Some("copy-totp"));
        let without_code = fields(&["password", "username"]);
        assert_eq!(
            default_action(&without_code, &settings),
            Some("copy-password")
        );
        settings.actions.copy_password = false;
        assert_eq!(
            default_action(&without_code, &settings),
            Some("copy-username")
        );
        settings.actions.copy_username = false;
        assert_eq!(default_action(&without_code, &settings), None);
    }

    #[test]
    fn trigger_is_removed_only_as_a_whole_word() {
        assert_eq!(search_term("  KP  git hub "), Some("git hub"));
        assert_eq!(search_term("kp"), Some(""));
        assert_eq!(search_term("kpop"), Some("kpop"));
        assert_eq!(search_term(" "), None);
    }

    #[test]
    fn copied_message_tells_the_time_only_if_it_is_cleared() {
        assert_eq!(
            copied_message("password", "GitHub", Some(30)),
            "Contraseña de GitHub copiada. Se borrará en 30 s."
        );
        assert_eq!(
            copied_message("username", "GitHub", None),
            "Usuario de GitHub copiado"
        );
    }
}
