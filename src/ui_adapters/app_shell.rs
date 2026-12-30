use cxx_qt::{CxxQtType, casting::Upcast};
use cxx_qt_lib::{QObjectMutPtr, QString, QStringList, QUrl};
use std::pin::Pin;
use zeroize::Zeroizing;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        include!("cxx-qt-lib/qurl.h");
        include!("cxx-qt-lib/qstringlist.h");

        type QString = cxx_qt_lib::QString;
        type QUrl = cxx_qt_lib::QUrl;
        type QStringList = cxx_qt_lib::QStringList;
    }

    extern "RustQt" {
        /// Application metadata, shortcuts, and desktop-shell actions exposed to QML.
        #[qobject]
        #[qml_element]
        /// Bundled application logo, available even when the icon theme lacks it.
        #[qproperty(QUrl, app_logo, cxx_name = "appLogo", READ, CONSTANT)]
        #[qproperty(QString, actions_json, cxx_name = "actionsJson", READ, NOTIFY)]
        #[qproperty(i32, idle_lock_seconds, cxx_name = "idleLockSeconds", READ, NOTIFY)]
        /// False when built without the `system-tray` feature; hides the SNI setting.
        #[qproperty(bool, tray_available, cxx_name = "trayAvailable", READ, CONSTANT)]
        /// Whether this session has the Plasma plasmoid as a tray surface.
        #[qproperty(
            bool,
            plasmoid_available,
            cxx_name = "plasmoidAvailable",
            READ,
            CONSTANT
        )]
        /// Whether the KDE StatusNotifierItem is shown; persisted in KConfig.
        #[qproperty(bool, show_tray_icon, cxx_name = "showTrayIcon", READ, NOTIFY)]
        /// Whether closing the window hides it instead of quitting; needs a tray surface.
        #[qproperty(bool, close_to_tray, cxx_name = "closeToTray", READ, NOTIFY)]
        /// Backup file handed over by the file manager; empty when none was given.
        #[qproperty(QUrl, launch_backup, cxx_name = "launchBackup", READ, CONSTANT)]
        /// Launcher action requested at startup (`newEntry` or `find`); empty when none.
        #[qproperty(QString, launch_action, cxx_name = "launchAction", READ, CONSTANT)]
        /// Whether the launch asked for the devices window (`--devices`).
        #[qproperty(bool, launch_devices, cxx_name = "launchDevices", READ, CONSTANT)]
        /// Started by the session autostart (`--background`): keep the window hidden.
        #[qproperty(bool, launch_background, cxx_name = "launchBackground", READ, CONSTANT)]
        /// Whether this platform can start the app with the session.
        #[qproperty(
            bool,
            autostart_available,
            cxx_name = "autostartAvailable",
            READ,
            CONSTANT
        )]
        /// Whether the app starts, hidden and locked, with the session.
        #[qproperty(bool, autostart, READ, NOTIFY)]
        type ShellController = super::ShellControllerRust;

        #[qinvokable]
        #[cxx_name = "configureShortcuts"]
        fn configure_shortcuts(self: Pin<&mut Self>);

        #[qinvokable]
        #[cxx_name = "showAboutApplicationDialog"]
        fn show_about_application_dialog(self: Pin<&mut Self>);

        #[qinvokable]
        #[cxx_name = "showHandbook"]
        fn show_handbook(self: Pin<&mut Self>, anchor: &QString);

        #[qinvokable]
        #[cxx_name = "showAboutKdeDialog"]
        fn show_about_kde_dialog(self: Pin<&mut Self>);

        #[qinvokable]
        #[cxx_name = "openBugReport"]
        fn open_bug_report(self: Pin<&mut Self>) -> bool;

        #[qinvokable]
        #[cxx_name = "showInFolder"]
        fn show_in_folder(self: Pin<&mut Self>, url: &QUrl);

        #[qinvokable]
        #[cxx_name = "receiveFileManagerError"]
        fn receive_file_manager_error(self: Pin<&mut Self>);

        #[qsignal]
        #[cxx_name = "fileManagerFailed"]
        fn file_manager_failed(self: Pin<&mut Self>);

        #[qinvokable]
        #[cxx_name = "setActionEnabled"]
        fn set_action_enabled(self: Pin<&mut Self>, id: QString, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setIdleLockSeconds"]
        fn set_idle_lock_seconds(self: Pin<&mut Self>, seconds: i32);

        #[qinvokable]
        #[cxx_name = "setShowTrayIcon"]
        fn set_show_tray_icon(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setCloseToTray"]
        fn set_close_to_tray(self: Pin<&mut Self>, enabled: bool);

        #[qinvokable]
        #[cxx_name = "setAutostart"]
        fn set_autostart(self: Pin<&mut Self>, enabled: bool);

        /// Vault lock state, pushed from QML so the tray icon and menu follow it.
        #[qinvokable]
        #[cxx_name = "setTrayLocked"]
        fn set_tray_locked(self: Pin<&mut Self>, locked: bool);

        /// The unlock that `org.kryptopass.Vault` asked for did not happen.
        #[qinvokable]
        #[cxx_name = "reportUnlockDismissed"]
        fn report_unlock_dismissed(self: &Self);

        /// Action chosen in the tray menu; emitted as `trayActionRequested` for QML.
        #[qinvokable]
        #[cxx_name = "receiveTrayAction"]
        fn receive_tray_action(self: Pin<&mut Self>, action: &QString);

        #[qsignal]
        #[cxx_name = "trayActionRequested"]
        fn tray_action_requested(self: Pin<&mut Self>, action: QString);

        /// Action from `org.kryptopass.Vault` (kp-bus), queued to the UI thread.
        #[qinvokable]
        #[cxx_name = "receiveBusAction"]
        fn receive_bus_action(self: Pin<&mut Self>, action: &QString, argument: &QString);

        #[qsignal]
        #[cxx_name = "busActionRequested"]
        fn bus_action_requested(self: Pin<&mut Self>, action: QString, argument: QString);

        /// Approvals waiting on org.kryptopass.Vault, as a JSON array.
        #[qinvokable]
        #[cxx_name = "busApprovals"]
        fn bus_approvals(self: &Self) -> QString;

        /// The accounts to choose from for the browser, as JSON; `null` if none.
        #[qinvokable]
        #[cxx_name = "fillChoice"]
        fn fill_choice(self: &Self) -> QString;

        /// The chosen account's position; negative to dismiss.
        #[qinvokable]
        #[cxx_name = "answerFillChoice"]
        fn answer_fill_choice(self: &Self, id: &QString, position: i32);

        /// Logins of the whole vault while accounts are being chosen, as JSON.
        #[qinvokable]
        #[cxx_name = "searchFillAccounts"]
        fn search_fill_accounts(self: &Self, text: &QString) -> QString;

        /// Chooses one of them, by its UUID.
        #[qinvokable]
        #[cxx_name = "answerFillOther"]
        fn answer_fill_other(self: &Self, id: &QString, item: &QString);

        /// Chooses a generated password that was never confirmed.
        #[qinvokable]
        #[cxx_name = "answerFillKept"]
        fn answer_fill_kept(self: &Self, id: &QString, kept: &QString);

        /// The new password the browser waits for, as JSON; `null` if none.
        #[qinvokable]
        #[cxx_name = "newPassword"]
        fn new_password(self: &Self) -> QString;

        /// An empty `value` dismisses it. `account` is a position, negative for
        /// a new one, whose `user` may be empty; `choices`, those of the generator as JSON.
        #[qinvokable]
        #[cxx_name = "answerNewPassword"]
        fn answer_new_password(
            self: &Self,
            id: &QString,
            value: &QString,
            user: &QString,
            account: i32,
            choices: &QString,
        );

        /// The login to correct before or after saving it, as JSON; `null` if none.
        #[qinvokable]
        #[cxx_name = "loginEdit"]
        fn login_edit(self: &Self) -> QString;

        /// An empty `password` leaves it as it was.
        #[qinvokable]
        #[cxx_name = "answerLoginEdit"]
        fn answer_login_edit(self: &Self, id: &QString, user: &QString, password: &QString);

        /// What to say after another password was written, as JSON.
        #[qinvokable]
        #[cxx_name = "adjustedPassword"]
        fn adjusted_password(self: &Self) -> QString;

        /// `deny`, `reader`, `item` or `program`.
        #[qinvokable]
        #[cxx_name = "answerBusApproval"]
        fn answer_bus_approval(self: &Self, id: &QString, answer: &QString) -> bool;

        /// Current level-2 and level-3 permissions, as JSON.
        #[qinvokable]
        #[cxx_name = "busGrants"]
        fn bus_grants(self: &Self) -> QString;

        /// Revokes a `reader`, `all` or `entry` permission.
        #[qinvokable]
        #[cxx_name = "revokeBusGrant"]
        fn revoke_bus_grant(
            self: &Self,
            kind: &QString,
            program: &QString,
            item_id: &QString,
        ) -> bool;

        /// Arguments of a later launch, forwarded by the single-instance service.
        #[qinvokable]
        #[cxx_name = "receiveActivation"]
        fn receive_activation(
            self: Pin<&mut Self>,
            arguments: &QStringList,
            working_directory: &QString,
        );

        /// Same meaning as `launchAction` and `launchBackup`, for a running instance.
        #[qsignal]
        #[cxx_name = "activationRequested"]
        fn activation_requested(self: Pin<&mut Self>, action: QString, backup: QUrl);
    }

    impl cxx_qt::Initialize for ShellController {}
}

pub struct ShellControllerRust {
    app_logo: QUrl,
    actions_json: QString,
    idle_lock_seconds: i32,
    tray_available: bool,
    plasmoid_available: bool,
    show_tray_icon: bool,
    close_to_tray: bool,
    launch_backup: QUrl,
    launch_action: QString,
    launch_devices: bool,
    launch_background: bool,
    autostart_available: bool,
    autostart: bool,
}

impl Default for ShellControllerRust {
    fn default() -> Self {
        Self {
            app_logo: QUrl::from(
                format!(
                    "qrc:/{}/icon.svg",
                    crate::app_info::APP.desktop_file_id.replace('.', "/")
                )
                .as_str(),
            ),
            actions_json: crate::ui_adapters::native_ffi::ffi::desktop_actions(),
            idle_lock_seconds: crate::ui_adapters::native_ffi::ffi::idle_lock_seconds(),
            tray_available: cfg!(feature = "system-tray"),
            plasmoid_available: plasma_session(),
            show_tray_icon: crate::ui_adapters::native_ffi::ffi::show_tray_icon(),
            close_to_tray: crate::ui_adapters::native_ffi::ffi::close_to_tray(),
            launch_backup: launch_backup_url(&crate::launch::startup().files),
            launch_action: QString::from(crate::launch::startup().action_id()),
            launch_devices: crate::launch::startup().devices,
            launch_background: crate::launch::startup().background,
            autostart_available: crate::autostart::supported(),
            autostart: crate::autostart::enabled(),
        }
    }
}

/// Plasma sessions load the bundled plasmoid for as long as this process owns
/// `org.kryptopass.desktop`; other desktops need the optional SNI instead.
fn plasma_session() -> bool {
    if std::env::var_os("KDE_FULL_SESSION").is_some() {
        return true;
    }
    std::env::var("XDG_CURRENT_DESKTOP").is_ok_and(|value| {
        value
            .split(':')
            .any(|part| part.eq_ignore_ascii_case("KDE"))
    })
}

/// Picks the first file naming an existing `.kpb` backup; the path is only
/// preselected for restore, never opened or executed.
fn launch_backup_url(files: &[String]) -> QUrl {
    for file in files {
        let path = std::path::Path::new(file);
        let is_backup = path
            .extension()
            .is_some_and(|extension| extension.eq_ignore_ascii_case("kpb"));
        if !is_backup {
            continue;
        }
        if let Ok(canonical) = path.canonicalize()
            && canonical.is_file()
        {
            return QUrl::from_local_file(&QString::from(canonical.to_string_lossy().as_ref()));
        }
    }
    QUrl::default()
}

impl cxx_qt::Initialize for qobject::ShellController {
    fn initialize(self: Pin<&mut Self>) {
        let show_tray_icon = *self.show_tray_icon();
        // A screenshot run must not register a real StatusNotifierItem.
        let install_tray = crate::launch::startup().screenshot.is_none();
        let base: Pin<&mut cxx_qt::QObject> = self.upcast_pin();
        // The connections are bound to this receiver and end with it.
        unsafe {
            let receiver =
                QObjectMutPtr::from_raw(std::ptr::from_mut(Pin::get_unchecked_mut(base)));
            crate::ui_adapters::native_ffi::ffi::install_activation_receiver(receiver);
            crate::ui_adapters::native_ffi::ffi::install_vault_bus_actions(receiver);
            if install_tray {
                crate::ui_adapters::native_ffi::ffi::install_system_tray(receiver);
            }
        }
        // A screenshot run must not take the vault owner's bus name either.
        if install_tray {
            crate::vault_bus::start();
            crate::ui_adapters::native_ffi::ffi::set_system_tray_enabled(show_tray_icon);
        }
    }
}

impl qobject::ShellController {
    pub fn receive_activation(
        self: Pin<&mut Self>,
        arguments: &QStringList,
        working_directory: &QString,
    ) {
        let options = crate::launch::forwarded(arguments, working_directory);
        let action = options.action_id();
        let backup = launch_backup_url(&options.files);
        if !action.is_empty() || backup.is_valid() {
            self.activation_requested(QString::from(action), backup);
        }
    }

    pub fn set_autostart(mut self: Pin<&mut Self>, enabled: bool) {
        // The file is the truth: read it back so a failed write shows the old state.
        let _ = crate::autostart::set_enabled(enabled);
        let now = crate::autostart::enabled();
        if *self.autostart() != now {
            self.as_mut().rust_mut().autostart = now;
            self.autostart_changed();
        }
    }

    pub fn set_idle_lock_seconds(mut self: Pin<&mut Self>, seconds: i32) {
        let seconds = seconds.clamp(0, 24 * 60 * 60);
        crate::ui_adapters::native_ffi::ffi::set_idle_lock_seconds(seconds);
        if *self.idle_lock_seconds() != seconds {
            self.as_mut().rust_mut().idle_lock_seconds = seconds;
            self.idle_lock_seconds_changed();
        }
    }

    pub fn set_show_tray_icon(mut self: Pin<&mut Self>, enabled: bool) {
        crate::ui_adapters::native_ffi::ffi::set_show_tray_icon(enabled);
        if *self.show_tray_icon() != enabled {
            self.as_mut().rust_mut().show_tray_icon = enabled;
            self.show_tray_icon_changed();
        }
    }

    pub fn set_close_to_tray(mut self: Pin<&mut Self>, enabled: bool) {
        crate::ui_adapters::native_ffi::ffi::set_close_to_tray(enabled);
        if *self.close_to_tray() != enabled {
            self.as_mut().rust_mut().close_to_tray = enabled;
            self.close_to_tray_changed();
        }
    }

    pub fn set_tray_locked(self: Pin<&mut Self>, locked: bool) {
        crate::ui_adapters::native_ffi::ffi::set_system_tray_locked(locked);
        crate::vault_bus::set_locked(locked);
    }

    pub fn report_unlock_dismissed(&self) {
        crate::vault_bus::unlock_dismissed();
    }

    pub fn receive_tray_action(self: Pin<&mut Self>, action: &QString) {
        self.tray_action_requested(action.clone());
    }

    pub fn receive_bus_action(self: Pin<&mut Self>, action: &QString, argument: &QString) {
        self.bus_action_requested(action.clone(), argument.clone());
    }

    pub fn bus_approvals(&self) -> QString {
        QString::from(crate::vault_bus::pending_json().as_str())
    }

    pub fn answer_bus_approval(&self, id: &QString, answer: &QString) -> bool {
        crate::vault_bus::answer(&id.to_string(), &answer.to_string())
    }

    pub fn fill_choice(&self) -> QString {
        QString::from(crate::fill_prompt::choice_json().as_str())
    }

    pub fn search_fill_accounts(&self, text: &QString) -> QString {
        QString::from(crate::fill_prompt::search(&text.to_string()).as_str())
    }

    pub fn answer_fill_other(&self, id: &QString, item: &QString) {
        crate::fill_prompt::answer_other(&id.to_string(), &item.to_string());
    }

    pub fn answer_fill_kept(&self, id: &QString, kept: &QString) {
        crate::fill_prompt::answer_kept(&id.to_string(), &kept.to_string());
    }

    pub fn new_password(&self) -> QString {
        QString::from(crate::password_prompt::question_json().as_str())
    }

    pub fn answer_new_password(
        &self,
        id: &QString,
        value: &QString,
        user: &QString,
        account: i32,
        choices: &QString,
    ) {
        let value = Zeroizing::new(value.to_string());
        crate::password_prompt::answer(
            &id.to_string(),
            &value,
            &user.to_string(),
            account,
            &choices.to_string(),
        );
    }

    pub fn login_edit(&self) -> QString {
        QString::from(crate::login_editor::draft_json().as_str())
    }

    pub fn answer_login_edit(&self, id: &QString, user: &QString, password: &QString) {
        let password = Zeroizing::new(password.to_string());
        crate::login_editor::answer(&id.to_string(), &user.to_string(), &password);
    }

    pub fn adjusted_password(&self) -> QString {
        QString::from(crate::password_prompt::said_json().as_str())
    }

    pub fn answer_fill_choice(&self, id: &QString, position: i32) {
        crate::fill_prompt::answer_choice(&id.to_string(), position);
    }

    pub fn bus_grants(&self) -> QString {
        QString::from(crate::vault_bus::grants_json().as_str())
    }

    pub fn revoke_bus_grant(&self, kind: &QString, program: &QString, item_id: &QString) -> bool {
        crate::vault_bus::revoke_grant(
            &kind.to_string(),
            &program.to_string(),
            &item_id.to_string(),
        )
    }

    pub fn show_about_application_dialog(self: Pin<&mut Self>) {
        crate::ui_adapters::native_ffi::ffi::show_about_application_dialog();
    }

    pub fn show_handbook(self: Pin<&mut Self>, anchor: &QString) {
        crate::ui_adapters::native_ffi::ffi::show_handbook(anchor);
    }

    pub fn show_about_kde_dialog(self: Pin<&mut Self>) {
        crate::ui_adapters::native_ffi::ffi::show_about_kde_dialog();
    }

    pub fn open_bug_report(self: Pin<&mut Self>) -> bool {
        crate::ui_adapters::native_ffi::ffi::open_bug_report()
    }

    pub fn show_in_folder(self: Pin<&mut Self>, url: &QUrl) {
        let base: Pin<&mut cxx_qt::QObject> = self.upcast_pin();
        // The native job is parented to this QObject and its callbacks use the receiver context.
        unsafe {
            let receiver =
                QObjectMutPtr::from_raw(std::ptr::from_mut(Pin::get_unchecked_mut(base)));
            crate::ui_adapters::native_ffi::ffi::show_in_folder(receiver, url);
        }
    }

    pub fn receive_file_manager_error(self: Pin<&mut Self>) {
        self.file_manager_failed();
    }

    pub fn set_action_enabled(self: Pin<&mut Self>, id: QString, enabled: bool) {
        crate::ui_adapters::native_ffi::ffi::set_action_enabled(&id, enabled);
    }

    pub fn configure_shortcuts(mut self: Pin<&mut Self>) {
        let value = crate::ui_adapters::native_ffi::ffi::configure_shortcuts();
        if self.actions_json() != &value {
            self.as_mut().rust_mut().actions_json = value;
            self.actions_json_changed();
        }
    }
}
