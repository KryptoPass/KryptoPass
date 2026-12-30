mod app_info;
mod autostart;
mod fill_prompt;
mod i18n;
mod icon_cache;
mod keyring;
mod launch;
mod login_editor;
mod markdown;
mod page_limits;
mod page_place;
mod password_prompt;
mod qt;
mod save_prompt;
mod ui_adapters;
mod vault_bus;

// The backend without UI, under the paths the adapters already use.
use kryptopass_backend::{
    backup, import, infrastructure, key_times, password_history, process_security, search, storage,
    transport_diagnostics, vault_access,
};

use app_info::APP;
use cxx_qt::casting::Upcast;
use cxx_qt_lib::{QQmlApplicationEngine, QQmlEngine, QQuickStyle, QString, QUrl};
use std::pin::Pin;
use tracing_subscriber::EnvFilter;
use tracing_subscriber::prelude::*;

const DEFAULT_STYLE: &str = "org.kde.desktop";

fn main() {
    init_tracing();
    process_security::prepare();

    let mut application = ui_adapters::application::new();
    let Some(app) = application.as_mut() else {
        tracing::error!("Failed to initialize QApplication");
        return;
    };

    i18n::set_up_catalogs();
    infrastructure::entry_icons::set_icon_normalizer(
        ui_adapters::native_ffi::ffi::normalize_entry_icon,
    );
    infrastructure::entry_icons::set_icon_rasterizer(
        ui_adapters::native_ffi::rasterize_icon_for_bus,
    );
    infrastructure::entry_icons::set_favicon_cache_reader(icon_cache::read_site_icon);
    infrastructure::entry_icons::set_favicon_cache_stamp(icon_cache::site_icon_stamp);
    // Registers KAboutData, which sets the application identity in one place.
    ui_adapters::native_ffi::ffi::initialize_desktop();
    icon_cache::install(&ui_adapters::native_ffi::ffi::cache_directory().to_string());
    let options = launch::process();
    let separate_instance = options.separate_instance();
    if !separate_instance && !ui_adapters::native_ffi::ffi::register_unique_application() {
        tracing::warn!("Could not register the single-instance D-Bus service");
    }
    ui_adapters::application::finish_desktop_registration();
    process_security::initialize();

    // Only the user's own instance answers the pinentry; helper instances never do.
    let _approval_server = if separate_instance {
        None
    } else {
        infrastructure::approvals::start()
    };

    configure_quick_style();

    let mut qml_engine = QQmlApplicationEngine::new();
    let Some(mut engine) = qml_engine.as_mut() else {
        tracing::error!("Failed to initialize QQmlApplicationEngine");
        return;
    };

    ui_adapters::native_ffi::ffi::block_qml_network(engine.as_mut().upcast_pin());
    ui_adapters::native_ffi::ffi::install_entry_icon_provider(engine.as_mut().upcast_pin());

    // Gives QML i18n() and i18nc(); `import org.kde.ki18n` adds the KI18n singleton.
    cxx_kde_frameworks::ki18n::setup_localized_context(engine.as_mut().upcast_pin());

    let base_engine: Pin<&mut QQmlEngine> = engine.as_mut().upcast_pin();
    base_engine
        .on_quit(|_| tracing::info!("QML requested application shutdown"))
        .release();

    let main_qml = format!(
        "qrc:/qt/qml/{}/ui/qml/Main.qml",
        APP.desktop_file_id.replace('.', "/")
    );
    engine.as_mut().load(&QUrl::from(main_qml.as_str()));
    match &options.screenshot {
        Some(path) => {
            ui_adapters::native_ffi::ffi::capture_screenshot(&QString::from(path), options.devices)
        }
        None => {
            ui_adapters::application::install_main_window_state_saver(engine.as_ref().get_ref())
        }
    }
    let exit_code = app.exec();
    key_times::finish();
    if exit_code != 0 {
        std::process::exit(exit_code);
    }
}

fn init_tracing() {
    let filter = EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("info"));

    tracing_subscriber::registry()
        .with(filter)
        .with(
            tracing_subscriber::fmt::layer()
                .with_filter(transport_diagnostics::PacketWarningFilter::new()),
        )
        .init();
}

fn configure_quick_style() {
    // Explicit user preferences take precedence over the KDE default.
    if std::env::var("QT_QUICK_CONTROLS_STYLE").is_err() {
        QQuickStyle::set_style(&QString::from(DEFAULT_STYLE));
    }
}
