//! KRunner D-Bus runner that forwards queries to a running KryptoPass.
//!
//! KRunner starts this service on demand and calls `org.kde.krunner1`. The
//! runner asks the app for non-secret candidates and only ever requests a
//! clipboard copy; secrets never cross this process.
//!
//! Any process of the session can call a D-Bus service, so every call is
//! checked: the sender must run one of [`CALLERS`] (KRunner itself, or
//! plasmashell for Kickoff and Milou). Anything else gets no matches and
//! cannot trigger a copy.

use std::collections::HashMap;
use std::path::Path;
use std::time::{Duration, Instant};

use kryptopass_process::{Procfs, identify, is_still, runs_one_of};
use serde::Deserialize;
use zbus::blocking::{Connection, Proxy};
use zbus::message::Header;
use zbus::names::BusName;
use zbus::zvariant::{OwnedValue, Value};

const APP_SERVICE: &str = "org.kryptopass.desktop";
const APP_PATH: &str = "/Runner";
const APP_INTERFACE: &str = "org.kryptopass.desktop.Runner";
const MATCH_PREFIX: &str = "kryptopass:";
const TRIGGER: &str = "kp";
const MAX_MATCHES: usize = 20;
/// How long one list of candidates answers queries. KRunner asks on every
/// keystroke; the app is asked at most once per session or per this period.
const CANDIDATES_TTL: Duration = Duration::from_secs(30);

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

#[derive(Clone, Deserialize)]
struct Candidate {
    id: String,
    title: String,
}

struct Runner {
    /// A second connection, so calls to the app and to the bus never block the
    /// served one.
    client: Connection,
    /// Candidates of the current KRunner session, dropped on `Teardown`.
    cached: Option<(Instant, Vec<Candidate>)>,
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

    fn candidates(&mut self) -> &[Candidate] {
        let fresh = self
            .cached
            .as_ref()
            .is_some_and(|(fetched, _)| fetched.elapsed() < CANDIDATES_TTL);
        if !fresh {
            self.cached = Some((Instant::now(), self.fetch_candidates()));
        }
        self.cached
            .as_ref()
            .map_or(&[], |(_, candidates)| candidates.as_slice())
    }

    fn fetch_candidates(&self) -> Vec<Candidate> {
        let Ok(proxy) = Proxy::new(&self.client, APP_SERVICE, APP_PATH, APP_INTERFACE) else {
            return Vec::new();
        };
        let Ok(json) = proxy.call::<_, _, String>("Candidates", &()) else {
            return Vec::new();
        };
        serde_json::from_str(&json).unwrap_or_default()
    }

    fn copy(&self, id: &str, field: &str) -> bool {
        let Ok(proxy) = Proxy::new(&self.client, APP_SERVICE, APP_PATH, APP_INTERFACE) else {
            return false;
        };
        proxy
            .call::<_, _, bool>("Copy", &(id, field))
            .unwrap_or(false)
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
        let needle = term.to_lowercase();
        let mut matches = Vec::new();
        for candidate in self.candidates() {
            if !needle.is_empty() && !candidate.title.to_lowercase().contains(&needle) {
                continue;
            }
            let exact = candidate.title.eq_ignore_ascii_case(&term);
            matches.push((
                format!("{MATCH_PREFIX}{}", candidate.id),
                candidate.title.clone(),
                "org.kryptopass.desktop".to_owned(),
                if exact { 100 } else { 10 },
                if exact { 1.0 } else { 0.8 },
                subtext(),
            ));
            if matches.len() >= MAX_MATCHES {
                break;
            }
        }
        matches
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
        let _ = self.copy(id, field);
    }

    #[zbus(name = "Teardown")]
    fn teardown(&mut self) {
        self.cached = None;
    }

    #[zbus(name = "SetActivationToken")]
    fn set_activation_token(&mut self, _token: String) {}
}

fn subtext() -> HashMap<String, OwnedValue> {
    let mut properties = HashMap::new();
    if let Ok(value) = OwnedValue::try_from(Value::from("KryptoPass")) {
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
        cached: None,
    };
    let _connection = zbus::blocking::connection::Builder::session()?
        .name("org.kryptopass.krunner")?
        .serve_at("/runner", runner)?
        .build()?;
    loop {
        std::thread::park();
    }
}
