//! Serves `org.kryptopass.Vault` (kp-bus) for this process, the vault owner.
//!
//! Bus calls arrive on zbus's own thread; [`UiHost`] queues them to the UI
//! thread, where `ShellController` re-emits them as `busActionRequested` for
//! QML. The lock state and the device list are pushed here as they change,
//! and QML answers approvals through [`answer`].

use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU32, Ordering};
use std::sync::{Arc, Mutex, OnceLock, PoisonError};

use kryptopass_bus::{
    Action, Answer, Config, CopyConfirmation, Device, FillChoice, FillNotice, FillQuestion, Host,
    LoginDraft, LoginEdit, OwnProgram, PasswordAnswer, PasswordNotice, PasswordQuestion,
    SaveAnswer, SaveQuestion, Service,
};
use zeroize::Zeroizing;

static SERVICE: OnceLock<Mutex<Option<Service>>> = OnceLock::new();
/// Copy of the clipboard setting for the bus thread: KConfig objects belong to
/// the thread that opened them.
static CLIPBOARD_SECONDS: AtomicU32 = AtomicU32::new(0);
/// The same for the profile of the generator.
static PASSWORD_PROFILE: Mutex<String> = Mutex::new(String::new());

struct UiHost;

impl Host for UiHost {
    fn dispatch(&self, action: Action) {
        crate::ui_adapters::native_ffi::ffi::dispatch_bus_action(action.name(), action.argument());
    }

    fn copy_secret(&self, value: Zeroizing<String>) {
        crate::ui_adapters::native_ffi::ffi::queue_sensitive_copy(value.as_str());
    }

    fn clipboard_seconds(&self) -> u32 {
        CLIPBOARD_SECONDS.load(Ordering::Relaxed)
    }

    fn password_profile(&self) -> String {
        PASSWORD_PROFILE
            .lock()
            .unwrap_or_else(PoisonError::into_inner)
            .clone()
    }

    fn choose_account(&self, question: &FillQuestion) -> Option<FillChoice> {
        crate::fill_prompt::choose_account(question)
    }

    fn confirm_other(&self, question: &FillQuestion) -> bool {
        crate::fill_prompt::confirm_other(question)
    }

    fn fill_notice(&self, notice: FillNotice) {
        crate::fill_prompt::tell(&notice);
    }

    fn close_questions(&self) {
        crate::fill_prompt::close();
        crate::password_prompt::close();
    }

    fn offer_save(&self, question: &SaveQuestion) -> Option<SaveAnswer> {
        crate::save_prompt::ask(question)
    }

    fn close_save_questions(&self, before: u64) {
        crate::save_prompt::close(before);
    }

    fn edit_login(&self, draft: &LoginDraft) -> Option<LoginEdit> {
        crate::login_editor::ask(draft)
    }

    fn close_edits(&self) {
        crate::login_editor::close();
    }

    fn save_failed(&self) {
        crate::save_prompt::tell_failed();
    }

    fn choose_password(&self, question: &PasswordQuestion) -> Option<PasswordAnswer> {
        crate::password_prompt::ask(question)
    }

    fn password_saved(&self, site: &str, user: &str) -> bool {
        crate::password_prompt::saved(site, user)
    }

    fn password_notice(&self, notice: &PasswordNotice) {
        crate::password_prompt::tell(notice);
    }

    fn confirm_password(&self, site: &str, user: &str) -> Option<bool> {
        crate::password_prompt::confirm(site, user)
    }
}

/// The runner, from its own package (kryptopass-krunner).
const KRUNNER_BINARY: &str = "kryptopass-krunner";

/// The browser extension's native host, from its own package
/// (kryptopass-extension).
const EXTENSION_HOST_BINARY: &str = "kryptopass-extension-host";

fn slot() -> &'static Mutex<Option<Service>> {
    SERVICE.get_or_init(|| Mutex::new(None))
}

pub fn installed_bin_dir() -> Option<PathBuf> {
    std::env::current_exe()
        .ok()
        .and_then(|exe| exe.parent().map(PathBuf::from))
}

/// Whether the runner this process would trust is there.
pub fn krunner_installed() -> bool {
    installed_bin_dir().is_some_and(|directory| directory.join(KRUNNER_BINARY).is_file())
}

/// Our own clients, installed next to this binary: level 2 without asking,
/// with the friendly name the approval window shows.
fn own_programs() -> Vec<OwnProgram> {
    let Some(directory) = installed_bin_dir() else {
        return Vec::new();
    };
    vec![
        OwnProgram {
            path: directory.join(KRUNNER_BINARY),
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
        fill_host: installed_bin_dir().map(|directory| directory.join(EXTENSION_HOST_BINARY)),
        browsers: kryptopass_browsers::executables().collect(),
    }
}

/// Seconds until a copied value is cleared; 0 if it is not.
pub fn set_clipboard_seconds(seconds: i32) {
    CLIPBOARD_SECONDS.store(u32::try_from(seconds).unwrap_or(0), Ordering::Relaxed);
}

/// The profile the generator uses for a program that does not choose one.
pub fn set_password_profile(id: String) {
    *PASSWORD_PROFILE
        .lock()
        .unwrap_or_else(PoisonError::into_inner) = id;
}

/// `automatic`, `session` or anything else for each entry, the strictest.
fn copy_confirmation(value: &str) -> CopyConfirmation {
    match value {
        "automatic" => CopyConfirmation::Automatic,
        "session" => CopyConfirmation::Session,
        _ => CopyConfirmation::EachEntry,
    }
}

fn apply_krunner_confirmation(service: &Service, value: &str) {
    if let Some(directory) = installed_bin_dir() {
        service.set_copy_confirmation(&directory.join(KRUNNER_BINARY), copy_confirmation(value));
    }
}

/// How often KRunner asks before copying; drops what it was already allowed.
pub fn set_krunner_confirmation(value: &str) {
    if let Some(service) = slot()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
    {
        apply_krunner_confirmation(service, value);
    }
}

/// The passphrase was not given: whoever waited for the unlock stops.
pub fn unlock_dismissed() {
    if let Some(service) = slot()
        .lock()
        .unwrap_or_else(PoisonError::into_inner)
        .as_ref()
    {
        service.unlock_dismissed();
    }
}

/// Takes the bus name. A second owner (another instance with
/// `--new-instance`) fails here and runs without it.
pub fn start() {
    let mut service = slot().lock().unwrap_or_else(PoisonError::into_inner);
    if service.is_some() {
        return;
    }
    use crate::ui_adapters::native_ffi::ffi;
    // SAFETY: called on the UI thread, which owns the application settings.
    set_clipboard_seconds(unsafe { ffi::auto_clear_seconds() });
    set_password_profile(ffi::generator_profile(&"password".into()).into());
    let vault = Arc::new(kryptopass_backend::bus_vault::BusVault);
    match Service::start(Arc::new(UiHost), vault, config(), true) {
        Ok(started) => {
            apply_krunner_confirmation(&started, &String::from(&ffi::krunner_copy_confirmation()));
            *service = Some(started);
        }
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
    if !locked {
        crate::password_prompt::remind();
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
    let service = slot().lock().unwrap_or_else(PoisonError::into_inner);
    let Some(service) = service.as_ref() else {
        return "[]".to_owned();
    };
    let list: Vec<serde_json::Value> = service
        .pending()
        .into_iter()
        .map(|approval| {
            let confirmation = service.copy_confirmation(&approval.program);
            serde_json::json!({
                "id": approval.id,
                "kind": approval.kind,
                "program": approval.program,
                "program_name": approval.program_name,
                "program_own": approval.program_own,
                "item": approval.item,
                "field": approval.field,
                "since": approval.since,
                // Whether to offer every entry, and whether that is the main answer.
                "all_entries": confirmation != Some(CopyConfirmation::EachEntry),
                "prefer_all": confirmation == Some(CopyConfirmation::Session),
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
        return r#"{"readers":[],"allEntries":[],"entries":[],"neverSave":[]}"#.to_owned();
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
        "neverSave": grants.never_save,
    })
    .to_string()
}

/// Revokes one permission: `reader`, `all` or `entry`; or `neverSave`, the
/// choice for the site in `program`.
pub fn revoke_grant(kind: &str, program: &str, item_id: &str) -> bool {
    let service = slot().lock().unwrap_or_else(PoisonError::into_inner);
    let Some(service) = service.as_ref() else {
        return false;
    };
    match kind {
        "reader" => service.revoke_reader(program),
        "all" => service.revoke_all_entries(program),
        "entry" => service.revoke_entry(program, item_id),
        "neverSave" => service.revoke_never_save(program),
        _ => false,
    }
}
