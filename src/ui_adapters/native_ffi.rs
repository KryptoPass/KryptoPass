use crate::icon_cache::{read_site_icon, store_site_icon};
use crate::infrastructure::entry_icons::{IconRaster, entry_icon_bytes};

// Shared native C++ functions used by the small Qt adapters.

/// Canonical vault PNG to the bounded RGBA pixels sent over the vault bus.
pub(crate) fn rasterize_icon_for_bus(png: &[u8]) -> Option<IconRaster> {
    let bytes = ffi::rasterize_entry_icon(png);
    if bytes.len() < 8 {
        return None;
    }
    let width = u32::from_le_bytes(bytes[0..4].try_into().ok()?);
    let height = u32::from_le_bytes(bytes[4..8].try_into().ok()?);
    Some(IconRaster {
        width,
        height,
        rgba: bytes[8..].to_vec(),
    })
}

#[cxx::bridge]
pub(crate) mod ffi {
    extern "Rust" {
        #[namespace = "kryptopass::desktop::native"]
        fn entry_icon_bytes(source: &str) -> Vec<u8>;
        #[namespace = "kryptopass::desktop::native"]
        fn read_site_icon(host: &str) -> Vec<u8>;
        #[namespace = "kryptopass::desktop::native"]
        fn store_site_icon(host: &str, png: &[u8]);
    }
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        include!("cxx-qt-lib/qstringlist.h");
        include!("cxx-qt-lib/qurl.h");
        include!("cxx-qt-lib/core/qobjectmutptr.h");
        include!("native/sensitive_clipboard.h");
        include!("native/kde_contacts.h");
        include!("native/generator_settings.h");
        include!("native/item_list_settings.h");
        include!("native/krunner_settings.h");
        include!("native/online_services.h");
        include!("native/entry_icons.h");
        include!("native/desktop_integration.h");
        include!("native/session_lock.h");
        include!("native/desktop_bus.h");
        include!("native/system_tray.h");
        include!("native/file_manager.h");
        include!("native/command_line.h");
        include!("native/qml_network.h");
        include!("cxx-qt-lib/qqmlengine.h");
        type QQmlEngine = cxx_qt_lib::QQmlEngine;

        #[namespace = "kryptopass::desktop::native"]
        fn normalize_entry_icon(bytes: &[u8]) -> Vec<u8>;
        #[namespace = "kryptopass::desktop::native"]
        fn install_entry_icon_provider(engine: Pin<&mut QQmlEngine>);
        #[namespace = "kryptopass::desktop::native"]
        fn block_qml_network(engine: Pin<&mut QQmlEngine>);
        #[namespace = "kryptopass::desktop::native"]
        fn prefetch_favicons(hosts: &QStringList);
        #[namespace = "kryptopass::desktop::native"]
        fn rasterize_entry_icon(bytes: &[u8]) -> Vec<u8>;
        #[namespace = "kryptopass::desktop::native"]
        fn cache_directory() -> QString;

        type QString = cxx_qt_lib::QString;
        #[namespace = "kryptopass::desktop::native"]
        fn initialize_desktop();
        #[namespace = "kryptopass::desktop::native"]
        fn capture_screenshot(path: &QString, devices_window: bool);
        #[namespace = "kryptopass::desktop::native"]
        fn translate_ui(source: &QString) -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn natural_date(year: i32, month: i32, day: i32) -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn desktop_actions() -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn set_action_enabled(id: &QString, enabled: bool);
        #[namespace = "kryptopass::desktop::native"]
        fn show_about_application_dialog();
        #[namespace = "kryptopass::desktop::native"]
        fn show_about_kde_dialog();
        #[namespace = "kryptopass::desktop::native"]
        fn show_handbook(anchor: &QString);
        #[namespace = "kryptopass::desktop::native"]
        fn open_bug_report() -> bool;
        #[namespace = "kryptopass::desktop::native"]
        fn configure_shortcuts() -> QString;
        type QStringList = cxx_qt_lib::QStringList;
        type QObjectMutPtr = cxx_qt_lib::QObjectMutPtr;
        type QUrl = cxx_qt_lib::QUrl;

        #[namespace = "kryptopass::desktop::native"]
        unsafe fn show_in_folder(receiver: QObjectMutPtr, url: &QUrl);

        #[namespace = "kryptopass::desktop::native"]
        unsafe fn install_session_lock_monitor(receiver: QObjectMutPtr);
        #[namespace = "kryptopass::desktop::native"]
        fn process_command_line() -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn parse_forwarded_command_line(
            arguments: &QStringList,
            working_directory: &QString,
        ) -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn register_unique_application() -> bool;
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn install_activation_receiver(receiver: QObjectMutPtr);
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn install_vault_bus_actions(receiver: QObjectMutPtr);
        #[namespace = "kryptopass::desktop::native"]
        fn dispatch_bus_action(action: &str, argument: &str);
        #[namespace = "kryptopass::desktop::native"]
        fn queue_sensitive_copy(text: &str);
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn install_system_tray(receiver: QObjectMutPtr);
        #[namespace = "kryptopass::desktop::native"]
        fn set_system_tray_enabled(enabled: bool);
        #[namespace = "kryptopass::desktop::native"]
        fn set_system_tray_locked(vault_locked: bool);
        #[namespace = "kryptopass::desktop::native"]
        fn show_tray_icon() -> bool;
        #[namespace = "kryptopass::desktop::native"]
        fn set_show_tray_icon(enabled: bool);
        #[namespace = "kryptopass::desktop::native"]
        fn close_to_tray() -> bool;
        #[namespace = "kryptopass::desktop::native"]
        fn set_close_to_tray(enabled: bool);
        #[namespace = "kryptopass::desktop::native"]
        fn idle_lock_seconds() -> i32;
        #[namespace = "kryptopass::desktop::native"]
        fn set_idle_lock_seconds(seconds: i32);
        #[namespace = "kryptopass::desktop::native"]
        fn krunner_copy_confirmation() -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn set_krunner_copy_confirmation(value: &QString);
        #[namespace = "kryptopass::desktop::native"]
        fn generator_kind() -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn generator_profile(kind: &QString) -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn set_generator_profile(kind: &QString, id: &QString);
        #[namespace = "kryptopass::desktop::native"]
        fn item_list_order() -> QString;
        #[namespace = "kryptopass::desktop::native"]
        fn set_item_list_order(order: &QString);

        #[namespace = "kryptopass::desktop::native"]
        unsafe fn copy_sensitive(text: &QString, auto_clear_seconds: i32) -> bool;
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn clear_owned();
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn auto_clear_seconds() -> i32;
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn set_auto_clear_seconds(seconds: i32);

        #[namespace = "kryptopass::desktop::native"]
        unsafe fn refresh_contacts(receiver: QObjectMutPtr);
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn open_contact_editor(receiver: QObjectMutPtr, uid: &QString);
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn choose_contact_for_key(receiver: QObjectMutPtr, fingerprint: &QString);
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn online_settings() -> QString;
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn save_online_settings(json: &QString) -> bool;
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn open_online_url(url: &QString) -> bool;
        #[namespace = "kryptopass::desktop::native"]
        unsafe fn open_contacts() -> bool;
    }
}
