//! Serves `org.kryptopass.Vault` (kp-bus) for this process, the vault owner.
//!
//! Bus calls arrive on zbus's own thread; [`UiHost`] queues them to the UI
//! thread, where `ShellController` re-emits them as `busActionRequested` for
//! QML. The lock state and the device list are pushed here as they change.

use std::sync::{Arc, Mutex, OnceLock, PoisonError};

use kryptopass_bus::{Action, Device, Host, Service};

static SERVICE: OnceLock<Mutex<Option<Service>>> = OnceLock::new();

struct UiHost;

impl Host for UiHost {
    fn dispatch(&self, action: Action) {
        crate::ui_adapters::native_ffi::ffi::dispatch_bus_action(action.name(), action.argument());
    }
}

fn slot() -> &'static Mutex<Option<Service>> {
    SERVICE.get_or_init(|| Mutex::new(None))
}

/// Takes the bus name. A second owner (another instance with
/// `--new-instance`) fails here and runs without it.
pub fn start() {
    let mut service = slot().lock().unwrap_or_else(PoisonError::into_inner);
    if service.is_some() {
        return;
    }
    match Service::start(Arc::new(UiHost), true) {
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
