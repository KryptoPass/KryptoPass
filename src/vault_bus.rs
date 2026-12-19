//! Serves `org.kryptopass.Vault` (kp-bus) for this process, the vault owner.
//!
//! Bus calls arrive on zbus's own thread; [`UiHost`] queues them to the UI
//! thread, where `ShellController` re-emits them as `busActionRequested` for
//! QML. The lock state and the device list are pushed here as they change,
//! and QML answers approvals through [`answer`].

use std::path::PathBuf;
use std::sync::{Arc, Mutex, OnceLock, PoisonError};

use kryptopass_bus::{Action, Answer, Config, Device, Host, Service};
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

/// Our own clients, installed next to this binary: level 2 without asking.
fn trusted_programs() -> Vec<PathBuf> {
    let Some(directory) = std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(PathBuf::from))
    else {
        return Vec::new();
    };
    vec![directory.join("kryptopass-krunner"), directory.join("kp")]
}

fn config() -> Config {
    let profile = kryptopass_backend::vault_access::profile_directory().ok();
    Config {
        trusted: trusted_programs(),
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
