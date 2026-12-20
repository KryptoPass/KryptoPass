//! Serves `org.kryptopass.Vault` (kp-bus) for this process, the vault owner.
//!
//! Bus calls arrive on zbus's own thread; [`UiHost`] queues them to the UI
//! thread, where `ShellController` re-emits them as `busActionRequested` for
//! QML. The lock state and the device list are pushed here as they change,
//! and QML answers approvals through [`answer`].

use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex, OnceLock, PoisonError};

use kryptopass_bus::{Action, Answer, Config, Device, Host, OwnProgram, Service};
use zeroize::Zeroizing;

static SERVICE: OnceLock<Mutex<Option<Service>>> = OnceLock::new();

struct UiHost;

impl Host for UiHost {
    fn dispatch(&self, action: Action) {
        crate::ui_adapters::native_ffi::ffi::dispatch_bus_action(action.name(), action.argument());
    }

    fn copy_secret(&self, value: Zeroizing<String>) {
        crate::ui_adapters::native_ffi::ffi::queue_sensitive_copy(value.as_str());
    }
}

fn slot() -> &'static Mutex<Option<Service>> {
    SERVICE.get_or_init(|| Mutex::new(None))
}

fn installed_bin_dir() -> Option<PathBuf> {
    std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(PathBuf::from))
}

/// Our own clients, installed next to this binary: level 2 without asking,
/// with the friendly name the approval window shows.
fn own_programs() -> Vec<OwnProgram> {
    let Some(directory) = installed_bin_dir() else {
        return Vec::new();
    };
    vec![
        OwnProgram {
            path: directory.join("kryptopass-krunner"),
            name: "KRunner".into(),
        },
        OwnProgram {
            path: directory.join("kp"),
            name: "KryptoPass CLI".into(),
        },
    ]
}

fn config() -> Config {
    let profile = kryptopass_backend::vault_access::profile_directory().ok();
    let own_programs = own_programs();
    let trusted = own_programs
        .iter()
        .map(|program| program.path.clone())
        .collect();
    Config {
        trusted,
        own_programs,
        grants_path: profile.map(|path| path.join("bus-grants-v1.json")),
    }
}

/// Takes the bus name. A second owner (another instance with
/// `--new-instance`) fails here and runs without it.
pub fn start() {
    let mut service = slot().lock().unwrap_or_else(PoisonError::into_inner);
    if service.is_some() {
        return;
    }
    let vault = Arc::new(kryptopass_backend::bus_vault::BusVault::new());
    match Service::start(Arc::new(UiHost), vault, config(), true) {
        Ok(started) => *service = Some(started),
        Err(error) => tracing::warn!(phase = "bus", %error, "vault bus not started"),
    }
}

pub fn set_locked(locked: bool) {
    if let Some(service) = slot()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
    {
        service.set_locked(locked);
    }
}

pub fn set_devices(devices: Vec<Device>) {
    if let Some(service) = slot()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
    {
        service.set_devices(devices);
    }
}

/// Waiting approvals as JSON for QML, oldest first.
pub fn pending_json() -> String {
    let pending = slot()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
        .map(Service::pending)
        .unwrap_or_default();
    let list: Vec<serde_json::Value> = pending
        .into_iter()
        .map(|approval| {
            serde_json::json!({
                "id": approval.id,
                "kind": approval.kind,
                "program": approval.program,
                "program_name": approval.program_name,
                "program_own": approval.program_own,
                "item": approval.item,
                "field": approval.field,
                "since": approval.since,
            })
        })
        .collect();
    serde_json::Value::Array(list).to_string()
}

/// `deny`, `reader`, `item` or `program`, from the approval window.
pub fn answer(id: &str, answer: &str) -> bool {
    let answer = match answer {
        "reader" => Answer::AllowReader,
        "item" => Answer::AllowItem,
        "program" => Answer::AllowProgram,
        _ => Answer::Deny,
    };
    slot()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
        .is_some_and(|service| service.answer(id, answer))
}

fn program_name(own: &[OwnProgram], program: &str) -> String {
    own.iter()
        .find(|known| known.path == Path::new(program))
        .map(|known| known.name.clone())
        .or_else(|| {
            Path::new(program)
                .file_name()
                .and_then(|name| name.to_str())
                .filter(|name| !name.is_empty())
                .map(str::to_owned)
        })
        .unwrap_or_else(|| program.to_owned())
}

/// Current D-Bus permissions as JSON for the settings window.
pub fn grants_json() -> String {
    let service = slot().lock().unwrap_or_else(PoisonError::into_inner);
    let Some(service) = service.as_ref() else {
        return r#"{"readers":[],"allEntries":[],"entries":[]}"#.to_owned();
    };
    let grants = service.grants();
    let own = own_programs();
    let program_json = |program: &String| {
        serde_json::json!({
            "program": program,
            "name": program_name(&own, program),
        })
    };
    let readers: Vec<_> = grants.readers.iter().map(program_json).collect();
    let all_entries: Vec<_> = grants.all_entries.iter().map(program_json).collect();
    let entries: Vec<_> = grants
        .entries
        .iter()
        .map(|grant| {
            serde_json::json!({
                "program": grant.program,
                "name": program_name(&own, &grant.program),
                "itemId": grant.item_id,
                "item": grant.item,
            })
        })
        .collect();
    serde_json::json!({
        "readers": readers,
        "allEntries": all_entries,
        "entries": entries,
    })
    .to_string()
}

/// Revokes one permission: `reader`, `all` or `entry`.
pub fn revoke_grant(kind: &str, program: &str, item_id: &str) -> bool {
    let service = slot().lock().unwrap_or_else(PoisonError::into_inner);
    let Some(service) = service.as_ref() else {
        return false;
    };
    match kind {
        "reader" => service.revoke_reader(program),
        "all" => service.revoke_all_entries(program),
        "entry" => service.revoke_entry(program, item_id),
        _ => false,
    }
}
