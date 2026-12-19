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
const MATCH_PREFIX: &str = "kryptopass:";
const TRIGGER: &str = "kp";
const MAX_MATCHES: u32 = 20;

/// Executables allowed to query the runner, separated by `:`. Packagers whose
/// Plasma lives elsewhere set `KP_KRUNNER_CALLERS` when building.
const CALLERS: &str = match option_env!("KP_KRUNNER_CALLERS") {
    Some(callers) => callers,
    None => "/usr/bin/krunner:/usr/bin/plasmashell",
};

/// The actions offered for every match, and the field each one copies.
const ACTIONS: &[(&str, &str, &str)] = &[
    ("copy-password", "password", "Copiar contraseña"),
    ("copy-username", "username", "Copiar usuario"),
    ("copy-totp", "totp", "Copiar código de verificación"),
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
    /// runs apart from the served connection.
    fn copy(&self, id: String, field: &'static str) {
        let Ok(proxy) = self.items() else {
            return;
        };
        std::thread::spawn(move || {
            if let Err(error) = proxy.call::<_, _, ()>("Copy", &(id.as_str(), field)) {
                eprintln!("kryptopass-krunner: copy refused: {error}");
            }
        });
    }
}

#[zbus::interface(name = "org.kde.krunner1")]
impl Runner {
    #[zbus(name = "Actions")]
    fn actions(&self) -> Vec<(String, String, String)> {
        ACTIONS
            .iter()
            .map(|(id, _, text)| ((*id).to_owned(), (*text).to_owned(), "edit-copy".to_owned()))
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
        self.search(&term)
            .into_iter()
            .filter(|item| !item.fields.is_empty())
            .map(|item| {
                let exact = item.title.eq_ignore_ascii_case(&term);
                (
                    format!("{MATCH_PREFIX}{}", item.id),
                    item.title.clone(),
                    "org.kryptopass.desktop".to_owned(),
                    if exact { 100 } else { 10 },
                    if exact { 1.0 } else { 0.8 },
                    subtext(&item),
                )
            })
            .collect()
    }

    #[zbus(name = "Run")]
    fn run(&mut self, #[zbus(header)] header: Header<'_>, match_id: String, action_id: String) {
        let Some(id) = match_id.strip_prefix(MATCH_PREFIX) else {
            return;
        };
        // KRunner sends an empty action for the default one (Enter): the password.
        let action = if action_id.is_empty() {
            "copy-password"
        } else {
            action_id.as_str()
        };
        let Some((_, field, _)) = ACTIONS.iter().find(|(known, _, _)| *known == action) else {
            eprintln!("kryptopass-krunner: ignored unknown action");
            return;
        };
        if !self.caller_allowed(&header) {
            return;
        }
        self.copy(id.to_owned(), field);
    }

    #[zbus(name = "Teardown")]
    fn teardown(&mut self) {}

    #[zbus(name = "SetActivationToken")]
    fn set_activation_token(&mut self, _token: String) {}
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
    };
    let _connection = zbus::blocking::connection::Builder::session()?
        .name("org.kryptopass.krunner")?
        .serve_at("/runner", runner)?
        .build()?;
    loop {
        std::thread::park();
    }
}
