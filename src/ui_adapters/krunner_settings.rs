use std::pin::Pin;

use cxx_qt::CxxQtType;
use cxx_qt_lib::{QString, QStringList};
use kryptopass_i18n::i18n;
use kryptopass_krunner_settings::{self as settings, Field, KRunnerSettings, RunActions};

use super::native_ffi::ffi as native_ffi;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        include!("cxx-qt-lib/qstringlist.h");

        type QString = cxx_qt_lib::QString;
        type QStringList = cxx_qt_lib::QStringList;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        /// Persistent KRunner plugin preferences exposed to the settings window.
        #[qobject]
        #[qml_element]
        /// False when the runner, a separate package, is not installed.
        #[qproperty(bool, available, READ, CONSTANT)]
        #[qproperty(bool, enabled, READ, NOTIFY)]
        #[qproperty(i32, category_relevance, cxx_name = "categoryRelevance", READ, NOTIFY)]
        /// `password`, `username` or `totp`.
        #[qproperty(QString, enter_copies, cxx_name = "enterCopies", READ, NOTIFY)]
        /// `automatic`, `session` or `entry`. The app keeps it, not the file
        /// shared with the runner.
        #[qproperty(
            QString,
            copy_confirmation,
            cxx_name = "copyConfirmation",
            READ,
            NOTIFY
        )]
        #[qproperty(bool, show_details, cxx_name = "showDetails", READ, NOTIFY)]
        #[qproperty(bool, notify_on_copy, cxx_name = "notifyOnCopy", READ, NOTIFY)]
        #[qproperty(bool, copy_password, cxx_name = "copyPassword", READ, NOTIFY)]
        #[qproperty(bool, copy_username, cxx_name = "copyUsername", READ, NOTIFY)]
        #[qproperty(bool, copy_totp, cxx_name = "copyTotp", READ, NOTIFY)]
        #[qproperty(
            QStringList,
            allowed_callers,
            cxx_name = "allowedCallers",
            READ,
            NOTIFY
        )]
        #[qproperty(QString, error_message, cxx_name = "errorMessage", READ, NOTIFY)]
        type KRunnerSettingsController = super::KRunnerSettingsControllerRust;

        #[qinvokable]
        #[cxx_name = "setEnabled"]
        fn update_enabled(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setCategoryRelevance"]
        fn update_category_relevance(self: Pin<&mut Self>, value: i32);

        #[qinvokable]
        #[cxx_name = "setEnterCopies"]
        fn update_enter_copies(self: Pin<&mut Self>, field: &QString);

        #[qinvokable]
        #[cxx_name = "setCopyConfirmation"]
        fn update_copy_confirmation(self: Pin<&mut Self>, value: &QString);

        #[qinvokable]
        #[cxx_name = "setShowDetails"]
        fn update_show_details(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setNotifyOnCopy"]
        fn update_notify_on_copy(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setCopyPassword"]
        fn update_copy_password(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setCopyUsername"]
        fn update_copy_username(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setCopyTotp"]
        fn update_copy_totp(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "addAllowedCaller"]
        fn add_allowed_caller(self: Pin<&mut Self>, path: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "removeAllowedCaller"]
        fn remove_allowed_caller(self: Pin<&mut Self>, path: &QString) -> bool;

        #[qinvokable]
        #[cxx_name = "resetAllowedCallers"]
        fn reset_allowed_callers(self: Pin<&mut Self>);

        #[qinvokable]
        #[cxx_name = "resetToDefaults"]
        fn reset_to_defaults(self: Pin<&mut Self>);
    }
}

pub struct KRunnerSettingsControllerRust {
    available: bool,
    enabled: bool,
    category_relevance: i32,
    enter_copies: QString,
    copy_confirmation: QString,
    show_details: bool,
    notify_on_copy: bool,
    copy_password: bool,
    copy_username: bool,
    copy_totp: bool,
    allowed_callers: QStringList,
    error_message: QString,
}

impl Default for KRunnerSettingsControllerRust {
    fn default() -> Self {
        let settings = settings::load();
        Self {
            available: crate::vault_bus::krunner_installed(),
            enabled: settings.enabled,
            category_relevance: settings.category_relevance,
            enter_copies: QString::from(settings.enter_copies.name()),
            copy_confirmation: native_ffi::krunner_copy_confirmation(),
            show_details: settings.show_details,
            notify_on_copy: settings.notify_on_copy,
            copy_password: settings.actions.copy_password,
            copy_username: settings.actions.copy_username,
            copy_totp: settings.actions.copy_totp,
            allowed_callers: string_list(settings.allowed_callers),
            error_message: QString::default(),
        }
    }
}

impl KRunnerSettingsControllerRust {
    fn settings(&self) -> KRunnerSettings {
        KRunnerSettings {
            enabled: self.enabled,
            category_relevance: self.category_relevance,
            enter_copies: Field::from_name(&String::from(&self.enter_copies)).unwrap_or_default(),
            show_details: self.show_details,
            notify_on_copy: self.notify_on_copy,
            actions: RunActions {
                copy_password: self.copy_password,
                copy_username: self.copy_username,
                copy_totp: self.copy_totp,
            },
            allowed_callers: self.allowed_callers.iter().map(String::from).collect(),
            ..KRunnerSettings::default()
        }
    }
}

fn string_list(values: Vec<String>) -> QStringList {
    let mut list = QStringList::default();
    for value in values {
        list.append(QString::from(value));
    }
    list
}

impl qobject::KRunnerSettingsController {
    fn apply_settings(mut self: Pin<&mut Self>, settings: KRunnerSettings) {
        let allowed_callers = string_list(settings.allowed_callers);
        self.as_mut().rust_mut().enabled = settings.enabled;
        self.as_mut().rust_mut().category_relevance = settings.category_relevance;
        self.as_mut().rust_mut().enter_copies = QString::from(settings.enter_copies.name());
        self.as_mut().rust_mut().show_details = settings.show_details;
        self.as_mut().rust_mut().notify_on_copy = settings.notify_on_copy;
        self.as_mut().rust_mut().copy_password = settings.actions.copy_password;
        self.as_mut().rust_mut().copy_username = settings.actions.copy_username;
        self.as_mut().rust_mut().copy_totp = settings.actions.copy_totp;
        self.as_mut().rust_mut().allowed_callers = allowed_callers;
        self.as_mut().enabled_changed();
        self.as_mut().category_relevance_changed();
        self.as_mut().enter_copies_changed();
        self.as_mut().show_details_changed();
        self.as_mut().notify_on_copy_changed();
        self.as_mut().copy_password_changed();
        self.as_mut().copy_username_changed();
        self.as_mut().copy_totp_changed();
        self.as_mut().allowed_callers_changed();
    }

    fn persist(mut self: Pin<&mut Self>) -> bool {
        match self.rust().settings().save() {
            Ok(()) => {
                self.as_mut().set_error_message(QString::default());
                true
            }
            Err(error) => {
                tracing::warn!(phase = "krunner_settings", %error, "KRunner settings not saved");
                self.as_mut().set_error_message(QString::from(i18n!(
                    "The KRunner settings could not be saved."
                )));
                false
            }
        }
    }

    fn replace_allowed_callers(mut self: Pin<&mut Self>, values: QStringList) {
        if self.allowed_callers() != &values {
            self.as_mut().rust_mut().allowed_callers = values;
            self.as_mut().allowed_callers_changed();
        }
    }

    fn set_error_message(mut self: Pin<&mut Self>, value: QString) {
        if self.error_message() == &value {
            return;
        }
        self.as_mut().rust_mut().error_message = value;
        self.as_mut().error_message_changed();
    }

    pub fn update_enabled(mut self: Pin<&mut Self>, enabled: bool) {
        if *self.enabled() == enabled {
            return;
        }
        self.as_mut().rust_mut().enabled = enabled;
        self.as_mut().enabled_changed();
        self.as_mut().persist();
    }

    pub fn update_category_relevance(mut self: Pin<&mut Self>, value: i32) {
        let value = settings::nearest_category_relevance(value);
        if *self.category_relevance() == value {
            return;
        }
        self.as_mut().rust_mut().category_relevance = value;
        self.as_mut().category_relevance_changed();
        self.as_mut().persist();
    }

    pub fn update_enter_copies(mut self: Pin<&mut Self>, field: &QString) {
        if self.enter_copies() == field || Field::from_name(&String::from(field)).is_none() {
            return;
        }
        self.as_mut().rust_mut().enter_copies = field.clone();
        self.as_mut().enter_copies_changed();
        self.as_mut().persist();
    }

    pub fn update_copy_confirmation(mut self: Pin<&mut Self>, value: &QString) {
        if self.copy_confirmation() == value {
            return;
        }
        native_ffi::set_krunner_copy_confirmation(value);
        // Read back, so the page shows what is really in force.
        let stored = native_ffi::krunner_copy_confirmation();
        crate::vault_bus::set_krunner_confirmation(&String::from(&stored));
        self.as_mut().rust_mut().copy_confirmation = stored;
        self.as_mut().copy_confirmation_changed();
    }

    pub fn update_show_details(mut self: Pin<&mut Self>, enabled: bool) {
        if *self.show_details() == enabled {
            return;
        }
        self.as_mut().rust_mut().show_details = enabled;
        self.as_mut().show_details_changed();
        self.as_mut().persist();
    }

    pub fn update_notify_on_copy(mut self: Pin<&mut Self>, enabled: bool) {
        if *self.notify_on_copy() == enabled {
            return;
        }
        self.as_mut().rust_mut().notify_on_copy = enabled;
        self.as_mut().notify_on_copy_changed();
        self.as_mut().persist();
    }

    pub fn update_copy_password(mut self: Pin<&mut Self>, enabled: bool) {
        if *self.copy_password() == enabled {
            return;
        }
        self.as_mut().rust_mut().copy_password = enabled;
        self.as_mut().copy_password_changed();
        self.as_mut().persist();
    }

    pub fn update_copy_username(mut self: Pin<&mut Self>, enabled: bool) {
        if *self.copy_username() == enabled {
            return;
        }
        self.as_mut().rust_mut().copy_username = enabled;
        self.as_mut().copy_username_changed();
        self.as_mut().persist();
    }

    pub fn update_copy_totp(mut self: Pin<&mut Self>, enabled: bool) {
        if *self.copy_totp() == enabled {
            return;
        }
        self.as_mut().rust_mut().copy_totp = enabled;
        self.as_mut().copy_totp_changed();
        self.as_mut().persist();
    }

    pub fn add_allowed_caller(mut self: Pin<&mut Self>, path: &QString) -> bool {
        let Some(normalized) = settings::canonical_program_path(&String::from(path)) else {
            self.as_mut().set_error_message(QString::from(i18n!(
                "Choose an existing program using an absolute path."
            )));
            return false;
        };
        let callers: Vec<String> = self.allowed_callers().iter().map(String::from).collect();
        if callers.iter().any(|existing| existing == &normalized) {
            self.as_mut().set_error_message(QString::default());
            return true;
        }
        let mut callers = callers;
        callers.push(normalized);
        self.as_mut().replace_allowed_callers(string_list(callers));
        self.as_mut().persist()
    }

    pub fn remove_allowed_caller(mut self: Pin<&mut Self>, path: &QString) -> bool {
        let target = String::from(path);
        let mut callers: Vec<String> = self.allowed_callers().iter().map(String::from).collect();
        let before = callers.len();
        callers.retain(|caller| caller != &target);
        if callers.len() == before {
            return false;
        }
        self.as_mut().replace_allowed_callers(string_list(callers));
        self.as_mut().persist()
    }

    pub fn reset_allowed_callers(mut self: Pin<&mut Self>) {
        self.as_mut()
            .replace_allowed_callers(string_list(settings::default_callers()));
        self.as_mut().persist();
    }

    pub fn reset_to_defaults(mut self: Pin<&mut Self>) {
        self.as_mut().apply_settings(KRunnerSettings::default());
        self.as_mut()
            .update_copy_confirmation(&QString::from("session"));
        self.as_mut().persist();
    }
}
