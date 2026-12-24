//! What other devices deleted: listing, restoring and dropping it.

use super::*;
use kryptopass_core::vault::VersionId;
use kryptopass_i18n::i18n;
use kryptopass_identity::DeviceId;

impl qobject::SecretsController {
    /// Lists it with its names. Decrypting may ask for a passphrase.
    pub fn load_deleted(mut self: Pin<&mut Self>) {
        if *self.locked() || *self.busy() {
            return;
        }
        let operation = self.as_mut().next_deleted_operation();
        self.as_mut().clear_error();
        self.as_mut().set_busy(true);
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            || -> anyhow::Result<String> {
                let deleted = open_session()?.vault().deleted_elsewhere()?;
                let rows: Vec<_> = deleted
                    .iter()
                    .map(|item| {
                        serde_json::json!({
                            "version": item.version.0.to_string(),
                            "title": item.title,
                            "device": DeviceId::from_bytes(item.deleted_by).to_string(),
                            "at": item.deleted_at_millis,
                        })
                    })
                    .collect();
                Ok(serde_json::Value::from(rows).to_string())
            },
            move |mut controller, result| {
                controller.as_mut().set_busy(false);
                if controller.as_ref().rust().deleted_operation != operation {
                    return;
                }
                match result {
                    Ok(rows) => controller.as_mut().set_deleted_json(QString::from(&rows)),
                    Err(error) => {
                        tracing::warn!(error = %format!("{error:#}"), "deleted items not listed");
                        controller
                            .as_mut()
                            .fail(i18n!("The deleted items could not be read. Try again."));
                    }
                }
            },
        );
    }

    pub fn close_deleted(mut self: Pin<&mut Self>) {
        self.as_mut().next_deleted_operation();
        self.set_deleted_json(QString::default());
    }

    /// Creates a new item with what the deleted one held.
    pub fn restore_deleted(self: Pin<&mut Self>, version: &QString) {
        self.change_deleted(
            version,
            i18n!("The item could not be restored. Try again."),
            |session, version| session.vault_mut().restore_deleted(version).map(drop),
        );
    }

    pub fn forget_deleted(self: Pin<&mut Self>, version: &QString) {
        self.change_deleted(
            version,
            i18n!("The item could not be deleted. Try again."),
            |session, version| session.vault_mut().forget_deleted(version),
        );
    }

    fn change_deleted(
        mut self: Pin<&mut Self>,
        version: &QString,
        failure: String,
        change: fn(&mut VaultSession, VersionId) -> Result<(), VaultError>,
    ) {
        if *self.busy() || *self.locked() {
            return;
        }
        let Ok(version) = Uuid::parse_str(&version.to_string()) else {
            self.as_mut()
                .fail(i18n!("The item was not found. Reload the vault."));
            return;
        };
        self.as_mut().start_mutation(false, failure, move || {
            change(&mut open_session()?, VersionId(version))?;
            Ok(MutationResult {
                snapshot: snapshot_after_mutation(),
                signal: MutationSignal::None,
                editor_operation: None,
            })
        });
    }

    fn next_deleted_operation(mut self: Pin<&mut Self>) -> u64 {
        let next = self.rust().deleted_operation.wrapping_add(1);
        self.as_mut().rust_mut().deleted_operation = next;
        next
    }

    fn set_deleted_json(mut self: Pin<&mut Self>, value: QString) {
        if self.deleted_json() != &value {
            self.as_mut().rust_mut().deleted_json = value;
            self.deleted_json_changed();
        }
    }
}
