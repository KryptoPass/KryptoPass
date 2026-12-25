use kryptopass_i18n::i18n;
use std::pin::Pin;
use std::sync::{
    Arc,
    atomic::{AtomicU64, Ordering},
};
use std::time::{SystemTime, UNIX_EPOCH};

use cxx_qt::{CxxQtType, Threading, casting::Upcast};
use cxx_qt_lib::{QObjectMutPtr, QString, QStringList, QUrl};
use kryptopass_app::{VaultSession, qr_payload};
use kryptopass_core::vault::{
    Conflict, FolderContents, FolderEdit, IconChoice, Item, ItemEdit, NewFolder, NewItem,
    Recipients, VaultError,
};
use kryptopass_core::{
    DiffKind, DiffTarget, EntryIcon, EntryIconAsset, FieldValue, FolderAppearance, FolderId,
    ItemContent, KeyFingerprint, RecipientSet, SecretId, Side, generate_totp, inspect_ssh_key,
    parse_totp_input,
};
use kryptopass_secure_memory::{SensitiveBytes, SensitiveText};
use uuid::Uuid;

use crate::infrastructure::GnuPgOpenPgp;
use crate::storage::paths as app_paths;
use crate::vault_access::{open_existing_session, open_session};

mod clipboard;
mod conflicts;
mod deleted;
mod detail;
mod editor;
mod generator;
mod history;
mod lifecycle;
mod mutation;
mod organize;

use super::item_issues;
use super::secrets_projection::{
    DetailView, EarlierVersion, EntryDraft, OpenedEntry, SshKeyMaterial, StoreSnapshot,
    content_field, content_projection, draft_matches_session, earlier_versions, editor_projection,
    field_text, kind_of, new_editor_projection, prepare_save, template_of,
};
use lifecycle::read_primary_key;
use mutation::{
    MutationFailure, MutationResult, MutationSignal, classify_failure, complete_summaries,
    item_meta, metadata_revision, parse_folder_id, parse_secret_id, read_store_snapshot,
    snapshot_after_mutation, snapshot_of,
};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        include!("cxx-qt-lib/qstringlist.h");
        include!("cxx-qt-lib/qurl.h");

        type QString = cxx_qt_lib::QString;
        type QStringList = cxx_qt_lib::QStringList;
        type QUrl = cxx_qt_lib::QUrl;
    }

    extern "RustQt" {
        /// Coordinates secret-store operations and exposes short-lived view projections.
        #[qobject]
        #[qml_element]
        #[qproperty(QStringList, entry_records, cxx_name = "entryRecords", READ, NOTIFY)]
        #[qproperty(QStringList, folder_records, cxx_name = "folderRecords", READ, NOTIFY)]
        #[qproperty(QString, detail_json, cxx_name = "detailJson", READ, NOTIFY)]
        #[qproperty(QString, version_json, cxx_name = "versionJson", READ, NOTIFY)]
        #[qproperty(QString, editor_json, cxx_name = "editorJson", READ, NOTIFY)]
        #[qproperty(QString, conflict_json, cxx_name = "conflictJson", READ, NOTIFY)]
        #[qproperty(QString, deleted_json, cxx_name = "deletedJson", READ, NOTIFY)]
        #[qproperty(QString, error_message, cxx_name = "errorMessage", READ, NOTIFY)]
        #[qproperty(
            QString,
            editor_error_field,
            cxx_name = "editorErrorField",
            READ,
            NOTIFY
        )]
        #[qproperty(QString, load_error, cxx_name = "loadError", READ, NOTIFY)]
        #[qproperty(bool, busy, READ, NOTIFY)]
        #[qproperty(bool, detail_busy, cxx_name = "detailBusy", READ, NOTIFY)]
        #[qproperty(bool, editor_busy, cxx_name = "editorBusy", READ, NOTIFY)]
        #[qproperty(bool, icon_busy, cxx_name = "iconBusy", READ, NOTIFY)]
        #[qproperty(bool, saving, READ, NOTIFY)]
        #[qproperty(bool, locked, READ, NOTIFY)]
        #[qproperty(bool, unlocking, READ, NOTIFY)]
        #[qproperty(bool, setup_required, cxx_name = "setupRequired", READ, NOTIFY)]
        #[qproperty(QString, primary_key, cxx_name = "primaryKey", READ, NOTIFY)]
        type SecretsController = super::SecretsControllerRust;

        #[qinvokable]
        #[cxx_name = "loadStore"]
        fn load_store(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "setActiveVault"]
        fn set_active_vault(self: Pin<&mut Self>, path: &QUrl);
        #[qinvokable]
        #[cxx_name = "lockVault"]
        fn lock_vault(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "lockForSession"]
        fn lock_for_session(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "setSessionBlocked"]
        fn set_session_blocked(self: Pin<&mut Self>, blocked: bool);
        #[qinvokable]
        #[cxx_name = "unlockVault"]
        fn unlock_vault(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "completeSetup"]
        fn complete_setup(self: Pin<&mut Self>, primary_key: &QString);
        #[qinvokable]
        #[cxx_name = "setPrimaryKey"]
        fn set_primary_key(self: Pin<&mut Self>, primary_key: &QString);
        #[qinvokable]
        #[cxx_name = "clearSensitiveState"]
        fn clear_sensitive_state(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "selectEntry"]
        fn select_entry(self: Pin<&mut Self>, id: &QString);
        #[qinvokable]
        #[cxx_name = "openEntry"]
        fn open_entry(self: Pin<&mut Self>, id: &QString);
        #[qinvokable]
        #[cxx_name = "saveEntry"]
        fn save_entry(self: Pin<&mut Self>, draft_json: &QString);
        #[qinvokable]
        #[cxx_name = "prepareEntryIcon"]
        fn prepare_entry_icon(self: Pin<&mut Self>, path: &QUrl);
        #[qinvokable]
        #[cxx_name = "prepareSshKey"]
        fn prepare_ssh_key(self: Pin<&mut Self>, path: &QUrl, passphrase: &QString);
        #[qinvokable]
        #[cxx_name = "prepareTotpQr"]
        fn prepare_totp_qr(self: Pin<&mut Self>, path: &QUrl);
        #[qinvokable]
        #[cxx_name = "copyField"]
        fn copy_field(self: Pin<&mut Self>, field: &QString);
        #[qinvokable]
        #[cxx_name = "copyUrl"]
        fn copy_url(self: Pin<&mut Self>, index: i32);
        #[qinvokable]
        #[cxx_name = "toggleField"]
        fn toggle_field(self: Pin<&mut Self>, field: &QString);
        #[qinvokable]
        #[cxx_name = "showQr"]
        fn show_qr(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "clearEditor"]
        fn clear_editor(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "togglePassword"]
        fn toggle_password(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "copyUsername"]
        fn copy_username(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "copyPassword"]
        fn copy_password(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "openHistoryVersion"]
        fn open_history_version(self: Pin<&mut Self>, index: i32);
        #[qinvokable]
        #[cxx_name = "closeHistoryVersion"]
        fn close_history_version(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "copyHistoryValue"]
        fn copy_history_value(self: Pin<&mut Self>, field: &QString);
        #[qinvokable]
        #[cxx_name = "copyHistoryUrl"]
        fn copy_history_url(self: Pin<&mut Self>, index: i32);
        #[qinvokable]
        #[cxx_name = "toggleHistoryPassword"]
        fn toggle_history_password(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "refreshTotp"]
        fn refresh_totp(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "copyTotp"]
        fn copy_totp(self: Pin<&mut Self>, next: bool);
        #[qinvokable]
        #[cxx_name = "saveFolder"]
        fn save_folder(
            self: Pin<&mut Self>,
            id: &QString,
            name: &QString,
            parent_id: &QString,
            icon: &QString,
            color: &QString,
        );
        #[qinvokable]
        #[cxx_name = "stepFolder"]
        fn step_folder(self: Pin<&mut Self>, id: &QString, direction: i32);

        #[qinvokable]
        #[cxx_name = "moveFolder"]
        fn move_folder(
            self: Pin<&mut Self>,
            id: &QString,
            parent_id: &QString,
            before_id: &QString,
        );
        #[qinvokable]
        #[cxx_name = "moveEntry"]
        fn move_entry(self: Pin<&mut Self>, id: &QString, folder_id: &QString);
        #[qinvokable]
        #[cxx_name = "setFavorite"]
        fn set_favorite(self: Pin<&mut Self>, id: &QString, favorite: bool);
        #[qinvokable]
        #[cxx_name = "setTrashed"]
        fn set_trashed(self: Pin<&mut Self>, id: &QString, trashed: bool);
        #[qinvokable]
        #[cxx_name = "removeEntry"]
        fn remove_entry(self: Pin<&mut Self>, id: &QString);
        #[qinvokable]
        #[cxx_name = "removeFolder"]
        fn remove_folder(self: Pin<&mut Self>, id: &QString, delete_contents: bool);
        #[qinvokable]
        #[cxx_name = "loadDeleted"]
        fn load_deleted(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "closeDeleted"]
        fn close_deleted(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "restoreDeleted"]
        fn restore_deleted(self: Pin<&mut Self>, version: &QString);
        #[qinvokable]
        #[cxx_name = "forgetDeleted"]
        fn forget_deleted(self: Pin<&mut Self>, version: &QString);
        #[qinvokable]
        #[cxx_name = "openConflict"]
        fn open_conflict(self: Pin<&mut Self>, id: &QString);
        #[qinvokable]
        #[cxx_name = "closeConflict"]
        fn close_conflict(self: Pin<&mut Self>);
        #[qinvokable]
        #[cxx_name = "toggleConflictValue"]
        fn toggle_conflict_value(self: Pin<&mut Self>, key: &QString);
        #[qinvokable]
        #[cxx_name = "resolveConflict"]
        fn resolve_conflict(self: Pin<&mut Self>, choices_json: &QString);
        #[qinvokable]
        #[cxx_name = "generatePassword"]
        fn generate_password(
            self: Pin<&mut Self>,
            length: i32,
            lowercase: bool,
            uppercase: bool,
            digits: bool,
            symbols: bool,
            excluded: &QString,
        );

        #[qsignal]
        #[cxx_name = "iconPrepared"]
        fn icon_prepared(self: Pin<&mut Self>, json: &QString);
        #[qsignal]
        #[cxx_name = "sshKeyPrepared"]
        fn ssh_key_prepared(self: Pin<&mut Self>, json: &QString);
        #[qsignal]
        #[cxx_name = "totpQrPrepared"]
        fn totp_qr_prepared(self: Pin<&mut Self>, json: &QString);
        #[qsignal]
        #[cxx_name = "editorReady"]
        fn editor_ready(self: Pin<&mut Self>);
        #[qsignal]
        #[cxx_name = "entrySaved"]
        fn entry_saved(self: Pin<&mut Self>, id: &QString);
        #[qsignal]
        #[cxx_name = "folderSaved"]
        fn folder_saved(self: Pin<&mut Self>, id: &QString);
        #[qsignal]
        #[cxx_name = "clipboardRequested"]
        fn clipboard_requested(self: Pin<&mut Self>, value: &QString);
        #[qsignal]
        #[cxx_name = "passwordGenerated"]
        fn password_generated(self: Pin<&mut Self>, value: &QString);
        #[qsignal]
        #[cxx_name = "operationFailed"]
        fn operation_failed(self: Pin<&mut Self>);
        /// gpg-agent does not forget the passphrase of some key.
        #[qsignal]
        #[cxx_name = "passphraseKept"]
        fn passphrase_kept(self: Pin<&mut Self>);
        #[qsignal]
        #[cxx_name = "operationSucceeded"]
        fn operation_succeeded(self: Pin<&mut Self>);
        #[qsignal]
        #[cxx_name = "vaultLocked"]
        fn vault_locked(self: Pin<&mut Self>);
        #[qsignal]
        #[cxx_name = "vaultActivated"]
        fn vault_activated(self: Pin<&mut Self>);
    }

    impl cxx_qt::Threading for SecretsController {}
    impl cxx_qt::Initialize for SecretsController {}
}

/// State owned by the QObject; decrypted values have zeroizing domain types.
pub struct SecretsControllerRust {
    entry_records: QStringList,
    folder_records: QStringList,
    detail_json: QString,
    editor_json: QString,
    version_json: QString,
    history_version_index: Option<usize>,
    error_message: QString,
    /// Template field id the last editor refusal pointed at; empty when it named none.
    editor_error_field: QString,
    /// Why the vault list could not load; empty otherwise. Only the list reads it: a refused
    /// save or a failed move is an error of that action, shown where the action happened.
    load_error: QString,
    /// Keep an overlapping detail-read failure from hiding a store-operation error.
    operation_error_active: bool,
    busy: bool,
    detail_busy: bool,
    editor_busy: bool,
    icon_busy: bool,
    staged_icon: Option<EntryIconAsset>,
    saving: bool,
    locked: bool,
    unlocking: bool,
    setup_required: bool,
    primary_key: QString,
    /// The key new items go to.
    primary: Option<KeyFingerprint>,
    /// Invalidates an in-flight unlock check when the vault is locked again.
    unlock_operation: u64,
    /// Grows on every lock, so what was read before one is never shown after.
    lock_epoch: u64,
    /// Grows with every list shown, so completing an older one is dropped.
    list_operation: u64,
    session_blocked: bool,
    selected_entry: Option<SecretId>,
    selected_revision: Option<u64>,
    detail_content: Option<ItemContent>,
    /// Earlier versions of the selected item, newest first.
    detail_versions: Vec<EarlierVersion>,
    /// The earlier version open in the history view.
    history_item: Option<Item>,
    history_password_revealed: bool,
    conflict_json: QString,
    /// What other devices deleted; empty while its dialog is closed.
    deleted_json: QString,
    /// Drops a listing that ends after its dialog closed or the vault locked.
    deleted_operation: u64,
    /// The conflict open for merging; its dialog reads it through `conflict_json`.
    conflict: Option<std::sync::Arc<Conflict>>,
    conflict_revealed: std::collections::BTreeSet<String>,
    password_revealed: bool,
    revealed_fields: std::collections::BTreeSet<String>,
    qr_source: Option<SensitiveText>,
    /// The content the editor opened; saving keeps what the form does not show.
    editor_content: Option<ItemContent>,
    staged_ssh: Option<(String, SshKeyMaterial)>,
    prepare_operation: u64,
    editor_session: Option<EditorSession>,
    load_operation: u64,
    active_vault_operation: u64,
    selection_operation: u64,
    selection_worker_active: bool,
    selection_cancel_epoch: Arc<AtomicU64>,
    /// Rapid UI changes replace this request while the active decrypt finishes.
    pending_selection: Option<(SecretId, u64)>,
    editor_operation: u64,
    editor_cancel_epoch: Arc<AtomicU64>,
}

impl Default for SecretsControllerRust {
    fn default() -> Self {
        Self {
            entry_records: QStringList::default(),
            folder_records: QStringList::default(),
            detail_json: QString::default(),
            editor_json: QString::default(),
            version_json: QString::default(),
            history_version_index: None,
            error_message: QString::default(),
            editor_error_field: QString::default(),
            load_error: QString::default(),
            operation_error_active: false,
            busy: false,
            detail_busy: false,
            editor_busy: false,
            icon_busy: false,
            staged_icon: None,
            saving: false,
            locked: true,
            unlocking: false,
            setup_required: false,
            primary_key: QString::default(),
            primary: None,
            unlock_operation: 0,
            lock_epoch: 0,
            list_operation: 0,
            session_blocked: false,
            selected_entry: None,
            selected_revision: None,
            detail_content: None,
            detail_versions: Vec::new(),
            history_item: None,
            history_password_revealed: false,
            conflict_json: QString::default(),
            deleted_json: QString::default(),
            deleted_operation: 0,
            conflict: None,
            conflict_revealed: std::collections::BTreeSet::new(),
            password_revealed: false,
            revealed_fields: std::collections::BTreeSet::new(),
            qr_source: None,
            editor_content: None,
            staged_ssh: None,
            prepare_operation: 0,
            editor_session: None,
            load_operation: 0,
            active_vault_operation: 0,
            selection_operation: 0,
            selection_worker_active: false,
            selection_cancel_epoch: Arc::new(AtomicU64::new(0)),
            pending_selection: None,
            editor_operation: 0,
            editor_cancel_epoch: Arc::new(AtomicU64::new(0)),
        }
    }
}

impl Drop for SecretsControllerRust {
    fn drop(&mut self) {
        crate::search::set_locked(true);
    }
}

#[derive(Clone, Copy)]
struct EditorSession {
    id: Option<SecretId>,
    revision: Option<u64>,
}

impl cxx_qt::Initialize for qobject::SecretsController {
    fn initialize(self: Pin<&mut Self>) {
        let thread = self.qt_thread();
        crate::key_times::start(move |_| {
            // The window may be gone while the program closes.
            let _ = thread.queue(|controller| controller.passphrase_kept());
        });
        let base: Pin<&mut cxx_qt::QObject> = self.upcast_pin();
        // The monitor is a QObject child and cannot outlive this receiver.
        unsafe {
            let receiver =
                QObjectMutPtr::from_raw(std::ptr::from_mut(Pin::get_unchecked_mut(base)));
            super::native_ffi::ffi::install_session_lock_monitor(receiver);
        }
    }
}

impl qobject::SecretsController {
    fn update_flags(
        mut self: Pin<&mut Self>,
        id: &QString,
        favorite: Option<bool>,
        trashed: Option<bool>,
    ) {
        if *self.busy() {
            return;
        }
        let Some(id) = parse_secret_id(&id.to_string()) else {
            self.as_mut()
                .fail(i18n!("The item was not found. Reload the vault."));
            return;
        };

        self.as_mut().start_mutation(
            false,
            i18n!("The item could not be changed. Try again."),
            move || {
                let mut session = open_session()?;
                let before_revision = item_meta(&session, id)?.revision;
                let mut edit = ItemEdit::new(id, before_revision);
                if let Some(favorite) = favorite {
                    edit = edit.favorite(favorite);
                }
                if let Some(trashed) = trashed {
                    edit = edit.trashed(trashed);
                }
                session.vault_mut().update_item(edit)?;
                drop(session);
                Ok(MutationResult {
                    snapshot: snapshot_after_mutation(),
                    signal: MutationSignal::MetadataChanged(id, before_revision),
                    editor_operation: None,
                })
            },
        );
    }

    fn start_mutation<Work>(
        mut self: Pin<&mut Self>,
        saving: bool,
        failure_message: impl Into<String>,
        work: Work,
    ) where
        Work: FnOnce() -> anyhow::Result<MutationResult> + Send + 'static,
    {
        let failure_message = failure_message.into();
        if *self.locked() {
            self.as_mut()
                .fail(i18n!("Unlock the vault to make changes."));
            return;
        }
        if *self.busy() {
            return;
        }
        self.as_mut().clear_error();
        self.as_mut().set_busy(true);
        self.as_mut().set_saving(saving);
        let epoch = self.as_ref().rust().lock_epoch;

        crate::qt::jobs::run_blocking(self.qt_thread(), work, move |mut controller, result| {
            controller.as_mut().set_busy(false);
            controller.as_mut().set_saving(false);
            match result {
                Ok(result) => {
                    {
                        let mut state = controller.as_mut().rust_mut();
                        let selected = state.selected_entry.zip(state.selected_revision);
                        if let Some(next_revision) =
                            metadata_revision(&result.signal, selected, &result.snapshot)
                        {
                            state.selected_revision = Some(next_revision);
                        }
                    }
                    match result.snapshot {
                        Ok(snapshot) => {
                            controller.as_mut().publish_if_current(snapshot, epoch);
                        }
                        Err(()) => {
                            controller.as_mut().set_operation_error(QString::from(i18n!(
                                "Change saved, but the list was not updated. Reload the vault."
                            )));
                        }
                    }
                    match result.signal {
                        MutationSignal::None | MutationSignal::MetadataChanged(_, _) => {}
                        MutationSignal::EntrySaved(id) => {
                            // The merge, if this saved one, is done.
                            controller.as_mut().close_conflict();
                            if result.editor_operation
                                == Some(controller.as_ref().rust().editor_operation)
                            {
                                controller.as_mut().clear_editor_projection();
                                controller.as_mut().set_editor_busy(false);
                                let id = QString::from(id);
                                controller.as_mut().entry_saved(&id);
                            }
                        }
                        MutationSignal::FolderSaved(id) => {
                            let id = QString::from(id);
                            controller.as_mut().folder_saved(&id);
                        }
                        MutationSignal::EntryRemoved(id) => {
                            if controller.as_ref().rust().selected_entry == Some(id) {
                                controller.as_mut().invalidate_selection();
                            }
                        }
                    }
                    controller.as_mut().operation_succeeded();
                }
                Err(error) => {
                    tracing::warn!(error = %format!("{error:#}"), "vault change failed");
                    match classify_failure(&error, &failure_message) {
                        MutationFailure::Field { field, message } => {
                            controller
                                .as_mut()
                                .set_editor_error_field(QString::from(field.as_str()));
                            controller
                                .as_mut()
                                .fail_message(QString::from(message.as_str()));
                        }
                        MutationFailure::Message(message) => controller.as_mut().fail(message),
                    }
                }
            }
        });
    }

    /// Shows a list read since `epoch`, unless the vault locked meanwhile.
    fn publish_if_current(self: Pin<&mut Self>, snapshot: StoreSnapshot, epoch: u64) {
        if self.as_ref().rust().lock_epoch == epoch {
            self.publish_snapshot(snapshot);
        }
    }

    /// Shows the list at once and completes it apart: opening the items it
    /// lacks takes time, and must never ask for a passphrase.
    fn publish_snapshot(mut self: Pin<&mut Self>, snapshot: StoreSnapshot) {
        let incomplete = snapshot.incomplete;
        self.as_mut().show_snapshot(snapshot);
        if incomplete {
            self.complete_list();
        }
    }

    fn complete_list(self: Pin<&mut Self>) {
        let operation = self.as_ref().rust().list_operation;
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            complete_summaries,
            move |controller: Pin<&mut Self>, result| {
                if controller.as_ref().rust().list_operation != operation {
                    return;
                }
                match result {
                    Ok(Some(snapshot)) => controller.show_snapshot(snapshot),
                    Ok(None) => {}
                    Err(error) => {
                        tracing::warn!(error = %format!("{error:#}"), "the list stays without some details");
                    }
                }
            },
        );
    }

    fn show_snapshot(mut self: Pin<&mut Self>, snapshot: StoreSnapshot) {
        {
            let mut state = self.as_mut().rust_mut();
            state.list_operation = state.list_operation.wrapping_add(1);
        }
        let hosts = snapshot
            .favicon_hosts
            .into_iter()
            .map(QString::from)
            .collect();
        crate::ui_adapters::native_ffi::ffi::prefetch_favicons(&hosts);
        let entries = snapshot
            .entries
            .into_iter()
            .map(|record| QString::from(record.as_str()))
            .collect();
        let folders = snapshot
            .folders
            .into_iter()
            .map(|record| QString::from(record.as_str()))
            .collect();

        if self.entry_records() != &entries {
            self.as_mut().rust_mut().entry_records = entries;
            self.as_mut().entry_records_changed();
        }
        if self.folder_records() != &folders {
            self.as_mut().rust_mut().folder_records = folders;
            self.as_mut().folder_records_changed();
        }
        crate::search::refresh_in_background("list");
    }

    fn set_detail_json(mut self: Pin<&mut Self>, value: QString) {
        if self.detail_json() != &value {
            self.as_mut().rust_mut().detail_json = value;
            self.detail_json_changed();
        }
    }

    fn set_version_json(mut self: Pin<&mut Self>, value: QString) {
        if self.version_json() != &value {
            self.as_mut().rust_mut().version_json = value;
            self.version_json_changed();
        }
    }

    fn set_editor_json(mut self: Pin<&mut Self>, value: QString) {
        if self.editor_json() != &value {
            self.as_mut().rust_mut().editor_json = value;
            self.editor_json_changed();
        }
    }

    fn set_error_message(mut self: Pin<&mut Self>, value: QString) {
        let value = crate::i18n::translate(&value);
        if self.error_message() != &value {
            self.as_mut().rust_mut().error_message = value;
            self.error_message_changed();
        }
    }

    fn set_editor_error_field(mut self: Pin<&mut Self>, value: QString) {
        if self.editor_error_field() != &value {
            self.as_mut().rust_mut().editor_error_field = value;
            self.editor_error_field_changed();
        }
    }

    fn set_load_error(mut self: Pin<&mut Self>, value: QString) {
        let value = crate::i18n::translate(&value);
        if self.load_error() != &value {
            self.as_mut().rust_mut().load_error = value;
            self.load_error_changed();
        }
    }

    fn clear_error(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().operation_error_active = false;
        self.set_error_message(QString::default());
    }

    fn fail(mut self: Pin<&mut Self>, message: impl Into<String>) {
        let message = message.into();
        self.as_mut()
            .set_operation_error(QString::from(message.as_str()));
        self.operation_failed();
    }

    /// Like [`Self::fail`], for a message built at runtime, such as which field was refused.
    fn fail_message(mut self: Pin<&mut Self>, message: QString) {
        self.as_mut().set_operation_error(message.clone());
        self.operation_failed();
    }

    fn fail_detail(mut self: Pin<&mut Self>, message: impl Into<String>) {
        let message = message.into();
        if !self.as_ref().rust().operation_error_active {
            self.as_mut()
                .set_error_message(QString::from(message.as_str()));
        }
        self.operation_failed();
    }

    fn clear_detail_error(mut self: Pin<&mut Self>) {
        if !self.as_ref().rust().operation_error_active {
            self.as_mut().set_error_message(QString::default());
        }
    }

    fn set_operation_error(mut self: Pin<&mut Self>, value: QString) {
        self.as_mut().rust_mut().operation_error_active = true;
        self.set_error_message(value);
    }

    fn clear_detail(mut self: Pin<&mut Self>) {
        self.as_mut().close_history_version();
        let mut state = self.as_mut().rust_mut();
        state.detail_content = None;
        state.detail_versions.clear();
        state.selected_entry = None;
        state.selected_revision = None;
        state.password_revealed = false;
        state.revealed_fields.clear();
        state.qr_source = None;
        self.as_mut().set_detail_json(QString::default());
    }

    fn clear_sensitive_state_contents(mut self: Pin<&mut Self>) {
        crate::search::set_locked(true);
        self.as_mut().close_conflict();
        self.as_mut().close_deleted();
        {
            let mut state = self.as_mut().rust_mut();
            state.selection_operation = state.selection_operation.wrapping_add(1);
            state
                .selection_cancel_epoch
                .store(state.selection_operation, Ordering::Release);
            state.pending_selection = None;
            state.editor_operation = state.editor_operation.wrapping_add(1);
            state
                .editor_cancel_epoch
                .store(state.editor_operation, Ordering::Release);
            state.editor_session = None;
        }
        self.as_mut().clear_detail();
        self.as_mut().set_detail_busy(false);
        self.as_mut().clear_editor_projection();
        self.as_mut().set_editor_busy(false);
        tracing::debug!(state = ?kryptopass_secure_memory::memory_diagnostics(), "Sensitive memory state cleared");
    }

    fn invalidate_selection(mut self: Pin<&mut Self>) {
        {
            let mut state = self.as_mut().rust_mut();
            state.selection_operation = state.selection_operation.wrapping_add(1);
            state
                .selection_cancel_epoch
                .store(state.selection_operation, Ordering::Release);
            state.pending_selection = None;
        }
        self.as_mut().clear_detail();
        self.as_mut().set_detail_busy(false);
    }

    fn clear_editor_projection(mut self: Pin<&mut Self>) {
        self.as_mut().rust_mut().editor_session = None;
        {
            let mut state = self.as_mut().rust_mut();
            state.staged_icon = None;
            state.editor_content = None;
            state.staged_ssh = None;
            state.prepare_operation = state.prepare_operation.wrapping_add(1);
        }
        crate::infrastructure::entry_icons::clear_stage();
        self.as_mut().set_icon_busy(false);
        self.as_mut().set_editor_json(QString::default());
        self.as_mut().set_editor_error_field(QString::default());
    }

    fn begin_editor_operation(mut self: Pin<&mut Self>) -> u64 {
        let mut state = self.as_mut().rust_mut();
        state.editor_operation = state.editor_operation.wrapping_add(1);
        state
            .editor_cancel_epoch
            .store(state.editor_operation, Ordering::Release);
        state.editor_operation
    }
}

impl qobject::SecretsController {
    fn set_busy(mut self: Pin<&mut Self>, value: bool) {
        if *self.busy() != value {
            self.as_mut().rust_mut().busy = value;
            self.busy_changed();
        }
    }

    fn set_detail_busy(mut self: Pin<&mut Self>, value: bool) {
        if *self.detail_busy() != value {
            self.as_mut().rust_mut().detail_busy = value;
            self.detail_busy_changed();
        }
    }

    fn set_editor_busy(mut self: Pin<&mut Self>, value: bool) {
        if *self.editor_busy() != value {
            self.as_mut().rust_mut().editor_busy = value;
            self.editor_busy_changed();
        }
    }

    fn set_icon_busy(mut self: Pin<&mut Self>, value: bool) {
        if *self.icon_busy() != value {
            self.as_mut().rust_mut().icon_busy = value;
            self.icon_busy_changed();
        }
    }

    fn set_saving(mut self: Pin<&mut Self>, value: bool) {
        if *self.saving() != value {
            self.as_mut().rust_mut().saving = value;
            self.saving_changed();
        }
    }

    fn set_unlocking(mut self: Pin<&mut Self>, value: bool) {
        if *self.unlocking() != value {
            self.as_mut().rust_mut().unlocking = value;
            self.unlocking_changed();
        }
    }

    fn set_locked(mut self: Pin<&mut Self>, value: bool) {
        if *self.locked() != value {
            crate::search::set_locked(value);
            {
                let mut state = self.as_mut().rust_mut();
                state.locked = value;
                if value {
                    state.lock_epoch = state.lock_epoch.wrapping_add(1);
                }
            }
            self.as_mut().locked_changed();
            if value {
                // After the change, so views keep their place for the unlock.
                self.as_mut().publish_snapshot(StoreSnapshot::default());
            }
        }
    }
}

fn activate_store_snapshot(
    path: std::path::PathBuf,
) -> anyhow::Result<(StoreSnapshot, bool, Option<KeyFingerprint>)> {
    let session = open_existing_session(path.clone())?;
    let snapshot = snapshot_of(&session)?;
    let primary = read_primary_key(&session)?;
    drop(session);
    let durable = app_paths::set_active_vault_path(crate::app_info::APP.desktop_file_id, &path)?;
    crate::infrastructure::entry_icons::bind_store(&path);
    Ok((snapshot, durable, primary))
}

fn unix_seconds() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs()
}
