use kryptopass_i18n::i18n;
use std::path::{Path, PathBuf};
use std::pin::Pin;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QString, QUrl};

use crate::backup::{
    BackupPublishOutcome, RestoreFailure, export_backup, inspect_backup, parse_selected_recipients,
    restore_backup,
};
use crate::infrastructure::GnuPgOpenPgp;
use crate::storage::paths as app_paths;
use kryptopass_openpgp::Recipients;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        include!("cxx-qt-lib/qurl.h");

        type QString = cxx_qt_lib::QString;
        type QUrl = cxx_qt_lib::QUrl;
    }

    extern "RustQt" {
        /// Exports and restores encrypted vault backup files.
        #[qobject]
        #[qml_element]
        #[qproperty(bool, busy, READ, NOTIFY)]
        #[qproperty(QString, error_message, cxx_name = "errorMessage", READ, NOTIFY)]
        #[qproperty(QString, status, READ, NOTIFY)]
        type BackupController = super::BackupControllerRust;

        #[qinvokable]
        #[cxx_name = "clearError"]
        fn clear_error(self: Pin<&mut Self>);

        #[qinvokable]
        #[cxx_name = "exportBackup"]
        fn export_backup(self: Pin<&mut Self>, path: &QUrl, recipients_json: &QString);

        #[qinvokable]
        #[cxx_name = "restoreBackup"]
        fn restore_backup(self: Pin<&mut Self>, input: &QUrl, output: &QUrl);

        /// Reads who can open a backup, without decrypting it. Answers with
        /// `backupInspected` and the same `request`.
        #[qinvokable]
        #[cxx_name = "inspectBackup"]
        fn inspect_backup(self: Pin<&mut Self>, input: &QUrl, request: i32);

        /// `result` is JSON: `state` ("encrypted", "notEncrypted", "unknown" or
        /// "unreadable"), `bytes`, `recipients` (key IDs) and `hidden`.
        #[qsignal]
        #[cxx_name = "backupInspected"]
        fn backup_inspected(self: Pin<&mut Self>, request: i32, result: &QString);

        #[qinvokable]
        #[cxx_name = "restoreManagedBackup"]
        fn restore_managed_backup(self: Pin<&mut Self>, input: &QUrl);

        /// Without `durable`, `status` says that the disk did not confirm the write.
        #[qsignal]
        #[cxx_name = "backupExported"]
        fn backup_exported(self: Pin<&mut Self>, path: &QUrl, durable: bool);

        #[qsignal]
        #[cxx_name = "backupRestored"]
        fn backup_restored(self: Pin<&mut Self>, path: &QUrl);

        #[qsignal]
        #[cxx_name = "operationFailed"]
        fn operation_failed(self: Pin<&mut Self>);
    }

    impl cxx_qt::Threading for BackupController {}
}

#[derive(Default)]
pub struct BackupControllerRust {
    busy: bool,
    error_message: QString,
    status: QString,
}

impl qobject::BackupController {
    pub fn clear_error(mut self: Pin<&mut Self>) {
        self.as_mut().set_error_message(QString::default());
        if !*self.busy() {
            self.as_mut().set_status(QString::default());
        }
    }

    pub fn export_backup(mut self: Pin<&mut Self>, path: &QUrl, recipients_json: &QString) {
        if *self.busy() {
            return;
        }
        let Some(path) = local_path(path) else {
            self.as_mut()
                .fail(i18n!("The backup destination is not a valid local path."));
            return;
        };
        let recipients = match parse_selected_recipients(&recipients_json.to_string()) {
            Ok(recipients) => recipients,
            Err(_) => {
                self.as_mut().fail(i18n!(
                    "Select at least one valid key to protect the backup."
                ));
                return;
            }
        };

        self.as_mut().clear_error();
        self.as_mut().set_busy(true);
        self.as_mut()
            .set_status(QString::from(i18n!("Encrypting and saving the backup…")));
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            move || export_backup(&path, recipients, &GnuPgOpenPgp).map(|outcome| (outcome, path)),
            move |mut controller, result| {
                controller.as_mut().set_busy(false);
                match result {
                    Ok((outcome, path)) => {
                        let durable = matches!(outcome, BackupPublishOutcome::Durable);
                        controller.as_mut().set_status(publish_status(outcome));
                        let url = path_to_url(&path);
                        controller.as_mut().backup_exported(&url, durable);
                    }
                    Err(_) => controller
                        .as_mut()
                        .fail(i18n!("The backup could not be saved. Check that you can write to the chosen folder and that the selected keys are still available.")),
                }
            },
        );
    }

    pub fn inspect_backup(self: Pin<&mut Self>, input: &QUrl, request: i32) {
        let path = local_path(input);
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            move || inspection(path.as_deref()),
            move |controller, result| {
                controller.backup_inspected(request, &QString::from(result.to_string()));
            },
        );
    }

    pub fn restore_managed_backup(mut self: Pin<&mut Self>, input: &QUrl) {
        if *self.busy() {
            return;
        }
        match app_paths::restored_vault_path(crate::app_info::APP.desktop_file_id) {
            Ok(path) => self.restore_backup(input, &path_to_url(&path)),
            Err(_) => self.as_mut().fail(
                i18n!("The private folder could not be prepared for the restore. Check the permissions and available space in the KryptoPass data folder."),
            ),
        }
    }

    pub fn restore_backup(mut self: Pin<&mut Self>, input: &QUrl, output: &QUrl) {
        if *self.busy() {
            return;
        }
        let (Some(input), Some(output)) = (local_path(input), local_path(output)) else {
            self.as_mut()
                .fail(i18n!("Select valid local files to restore."));
            return;
        };

        self.as_mut().clear_error();
        self.as_mut().set_busy(true);
        self.as_mut()
            .set_status(QString::from(i18n!("Decrypting and checking the backup…")));
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            move || restore_backup(&input, &output, &GnuPgOpenPgp).map(|outcome| (outcome, output)),
            move |mut controller, result| {
                controller.as_mut().set_busy(false);
                match result {
                    Ok((outcome, path)) => {
                        controller.as_mut().set_status(publish_status(outcome));
                        let url = path_to_url(&path);
                        controller.as_mut().backup_restored(&url);
                    }
                    Err(error) => controller.as_mut().fail(restore_error_message(&error)),
                }
            },
        );
    }

    fn set_busy(mut self: Pin<&mut Self>, value: bool) {
        if *self.busy() != value {
            self.as_mut().rust_mut().busy = value;
            self.busy_changed();
        }
    }

    fn set_error_message(mut self: Pin<&mut Self>, value: QString) {
        let value = crate::i18n::translate(&value);
        if self.error_message() != &value {
            self.as_mut().rust_mut().error_message = value;
            self.error_message_changed();
        }
    }

    fn set_status(mut self: Pin<&mut Self>, value: QString) {
        let value = crate::i18n::translate(&value);
        if self.status() != &value {
            self.as_mut().rust_mut().status = value;
            self.status_changed();
        }
    }

    fn fail(mut self: Pin<&mut Self>, message: impl Into<String>) {
        let message = message.into();
        self.as_mut()
            .set_error_message(QString::from(message.as_str()));
        self.as_mut().set_status(QString::from(message.as_str()));
        self.operation_failed();
    }
}

fn inspection(path: Option<&Path>) -> serde_json::Value {
    let Some(Ok(found)) = path.map(inspect_backup) else {
        return serde_json::json!({"state": "unreadable"});
    };
    let (state, ids, hidden) = match found.recipients {
        Some(Recipients::Keys { ids, hidden }) => ("encrypted", ids, hidden),
        Some(Recipients::None) => ("notEncrypted", Vec::new(), false),
        None => ("unknown", Vec::new(), false),
    };
    serde_json::json!({
        "state": state,
        "bytes": found.bytes,
        "recipients": ids,
        "hidden": hidden,
    })
}

fn local_path(url: &QUrl) -> Option<PathBuf> {
    if !url.is_valid() || !url.is_local_file() || url.has_query() || url.has_fragment() {
        return None;
    }
    let path = url.to_local_file()?.to_string();
    (!path.is_empty()).then(|| PathBuf::from(path))
}

fn path_to_url(path: &Path) -> QUrl {
    QUrl::from_local_file(&QString::from(path.to_string_lossy().as_ref()))
}

fn publish_status(outcome: BackupPublishOutcome) -> QString {
    match outcome {
        BackupPublishOutcome::Durable => QString::from(i18n!("File saved successfully.")),
        BackupPublishOutcome::PublishedButDurabilityUnconfirmed => QString::from(i18n!(
            "The file was saved, but it could not be confirmed that all changes reached the disk. Keep the original backup."
        )),
    }
}

fn restore_error_message(error: &anyhow::Error) -> String {
    match error.downcast_ref::<RestoreFailure>() {
        Some(RestoreFailure::Input) => i18n!(
            "The backup could not be read. Select an accessible backup file; it may have been moved or exceed the allowed size."
        ),
        Some(RestoreFailure::Destination) => i18n!(
            "The new vault could not be created. Check the available space and try the restore again."
        ),
        Some(RestoreFailure::Decryption) => i18n!(
            "The backup could not be decrypted. You need the private key of someone with access to it. Check that it is imported and try again; enter your passphrase if you are asked for it. The file may also be damaged."
        ),
        Some(RestoreFailure::InvalidBackup) => i18n!(
            "The decrypted file is not a compatible KryptoPass backup or is damaged. Select another backup or try a newer version of KryptoPass."
        ),
        None => i18n!(
            "The restore could not be completed. Check the available space and the permissions of the KryptoPass data folder."
        ),
    }
}
