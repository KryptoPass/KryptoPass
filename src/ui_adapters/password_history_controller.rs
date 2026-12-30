//! The history of generated passwords, for its window. The passwords stay here
//! while it is open; QML gets one at a time.

use std::pin::Pin;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kryptopass_bus::VaultError;
use kryptopass_i18n::i18n;

use crate::password_history::{self, GeneratedPassword, PasswordState, Saving};

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        #[qobject]
        #[qml_element]
        /// `[{id, address, user, item, created, state}]`, the newest first;
        /// `created` in milliseconds, `state` is `unsaved`, `saved` or `unused`.
        #[qproperty(QString, entries_json, cxx_name = "entriesJson", READ, NOTIFY)]
        #[qproperty(bool, busy, READ, NOTIFY)]
        /// The history could not be read.
        #[qproperty(bool, unreadable, READ, NOTIFY)]
        type PasswordHistoryController = super::PasswordHistoryControllerRust;

        #[qinvokable]
        fn load(self: Pin<&mut Self>);

        /// Empty if it is not there.
        #[qinvokable]
        fn secret(self: &Self, id: &QString) -> QString;

        /// Puts it in the vault; `replaces` allows it over another password.
        #[qinvokable]
        fn save(self: Pin<&mut Self>, id: &QString, replaces: bool);

        #[qinvokable]
        fn remove(self: Pin<&mut Self>, id: &QString);

        /// Forgets what was read.
        #[qinvokable]
        fn clear(self: Pin<&mut Self>);

        /// `item` has it now.
        #[qsignal]
        fn saved(self: Pin<&mut Self>, item: &QString);

        /// Nothing was saved: the account called `title` has another password.
        #[qsignal]
        #[cxx_name = "replaceAsked"]
        fn replace_asked(self: Pin<&mut Self>, id: &QString, title: &QString);

        #[qsignal]
        fn failed(self: Pin<&mut Self>, message: &QString);
    }

    impl cxx_qt::Threading for PasswordHistoryController {}
}

#[derive(Default)]
pub struct PasswordHistoryControllerRust {
    entries_json: QString,
    busy: bool,
    unreadable: bool,
    entries: Vec<GeneratedPassword>,
    /// Grows with each `clear`, which leaves what is running without use.
    session: u64,
}

/// What an operation ends with, besides the new list.
enum Done {
    Nothing,
    Saved(String),
    Replaces { id: String, title: String },
    Failed(String),
}

impl qobject::PasswordHistoryController {
    pub fn load(self: Pin<&mut Self>) {
        self.run(|| Done::Nothing);
    }

    pub fn secret(&self, id: &QString) -> QString {
        let id = String::from(id);
        self.entries
            .iter()
            .find(|entry| entry.id == id)
            .map(|entry| QString::from(entry.password.as_str()))
            .unwrap_or_default()
    }

    pub fn save(self: Pin<&mut Self>, id: &QString, replaces: bool) {
        let id = String::from(id);
        self.run(move || match password_history::save(&id, replaces) {
            Ok(Saving::Saved(item)) => Done::Saved(item),
            Ok(Saving::Replaces(title)) => Done::Replaces { id, title },
            Err(error) => {
                tracing::warn!(phase = "password", ?error, "not saved from the history");
                Done::Failed(match error {
                    VaultError::Locked => i18n!("Unlock the vault to save the password."),
                    _ => i18n!("The password could not be saved. It is still here."),
                })
            }
        });
    }

    pub fn remove(self: Pin<&mut Self>, id: &QString) {
        let id = String::from(id);
        self.run(move || match password_history::remove(&id) {
            Ok(()) => Done::Nothing,
            Err(error) => {
                tracing::warn!(phase = "password", error = %format!("{error:#}"), "not removed from the history");
                Done::Failed(i18n!("The password could not be deleted. Try again."))
            }
        });
    }

    pub fn clear(mut self: Pin<&mut Self>) {
        let session = self.session.wrapping_add(1);
        self.as_mut().rust_mut().session = session;
        self.as_mut().set_busy(false);
        self.show(Some(Vec::new()));
    }

    /// One at a time: the window disables its actions meanwhile.
    fn run(mut self: Pin<&mut Self>, work: impl FnOnce() -> Done + Send + 'static) {
        if self.busy {
            return;
        }
        self.as_mut().set_busy(true);
        let session = self.session;
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            move || {
                let done = work();
                // Nothing changed: the passphrase may have just been refused.
                let same = matches!(done, Done::Failed(_) | Done::Replaces { .. });
                let entries = (!same).then(|| {
                    password_history::entries()
                        .inspect_err(|error| {
                            tracing::warn!(phase = "password", error = %format!("{error:#}"), "history not read");
                        })
                        .ok()
                });
                (done, entries)
            },
            move |mut controller, (done, entries)| {
                let current = controller.session == session;
                if current {
                    controller.as_mut().set_busy(false);
                    if let Some(entries) = entries {
                        controller.as_mut().show(entries);
                    }
                }
                match done {
                    // The list of the vault changed, whoever is looking.
                    Done::Saved(item) => controller.saved(&QString::from(item)),
                    Done::Replaces { id, title } if current => {
                        controller.replace_asked(&QString::from(id), &QString::from(title));
                    }
                    Done::Failed(message) if current => {
                        controller.failed(&QString::from(message));
                    }
                    _ => {}
                }
            },
        );
    }

    fn show(mut self: Pin<&mut Self>, entries: Option<Vec<GeneratedPassword>>) {
        let unreadable = entries.is_none();
        let entries = entries.unwrap_or_default();
        let json = QString::from(entries_json(&entries));
        {
            let mut state = self.as_mut().rust_mut();
            state.entries = entries;
            state.entries_json = json;
            state.unreadable = unreadable;
        }
        self.as_mut().entries_json_changed();
        self.unreadable_changed();
    }

    fn set_busy(mut self: Pin<&mut Self>, busy: bool) {
        if self.busy != busy {
            self.as_mut().rust_mut().busy = busy;
            self.busy_changed();
        }
    }
}

fn entries_json(entries: &[GeneratedPassword]) -> String {
    let rows: Vec<serde_json::Value> = entries
        .iter()
        .map(|entry| {
            serde_json::json!({
                "id": entry.id,
                "address": entry.address(),
                "user": entry.user,
                "item": entry.item,
                "created": entry.created.saturating_mul(1000),
                "state": match entry.state {
                    PasswordState::Unsaved => "unsaved",
                    PasswordState::Saved => "saved",
                    PasswordState::Unused => "unused",
                },
            })
        })
        .collect();
    serde_json::Value::Array(rows).to_string()
}
