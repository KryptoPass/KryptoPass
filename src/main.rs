mod app_info;
mod autostart;
mod error;
mod fill_prompt;
mod i18n;
mod interface;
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
    backup, icons, import, infrastructure, key_times, password_history, process_security, search,
    storage, transport_diagnostics, vault_access,
};

use anyhow::anyhow;
use cxx_qt::casting::Upcast;
use cxx_qt_lib::{QQmlApplicationEngine, QQmlEngine, QString};
use error::AppError;
use interface::InterfaceConfig;
use std::pin::Pin;
use std::process::ExitCode;
use tracing_subscriber::EnvFilter;
use tracing_subscriber::prelude::*;

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            tracing::error!(code = error.code(), "Fatal: {error:#}");
            ExitCode::from(error.code())
        }
    }
}

fn run() -> Result<(), AppError> {
    init_tracing();
    process_security::prepare();

    let mut application = ui_adapters::application::new();
    let app = application.as_mut().ok_or(AppError::Qt)?;

    i18n::set_up_catalogs();
    // Registers KAboutData, which sets the application identity in one place.
    ui_adapters::native_ffi::ffi::initialize_desktop();
    let options = launch::process()?;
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

    let interface = InterfaceConfig::default();
    interface::set_style(&interface);

    let mut qml_engine = QQmlApplicationEngine::new();
    let mut engine = qml_engine.as_mut().ok_or(AppError::InterfaceEngine)?;

    ui_adapters::native_ffi::ffi::block_qml_network(engine.as_mut().upcast_pin());
    kp_icons::install(engine.as_mut().upcast_pin(), icons::handle);

    // Gives QML i18n() and i18nc(); `import org.kde.ki18n` adds the KI18n singleton.
    cxx_kde_frameworks::ki18n::setup_localized_context(engine.as_mut().upcast_pin());

    let base_engine: Pin<&mut QQmlEngine> = engine.as_mut().upcast_pin();
    base_engine
        .on_quit(|_| tracing::info!("QML requested application shutdown"))
        .release();

    interface::load_main_window(engine.as_mut(), &interface)?;
    match &options.screenshot {
        Some(path) => {
            ui_adapters::native_ffi::ffi::capture_screenshot(&QString::from(path), options.devices)
        }
        None => {
            ui_adapters::application::install_main_window_state_saver(engine.as_ref().get_ref())
        }
    }
    let status = app.exec();
    icons::close();
    key_times::finish();
    match status {
        0 => Ok(()),
        _ if options.screenshot.is_some() => Err(AppError::Screenshot),
        _ => Err(anyhow!("Qt ended with {status}").into()),
    }
}

fn init_tracing() {
    let mut filter = EnvFilter::try_from_default_env().unwrap_or_else(|_| EnvFilter::new("info"));
    // Below this they write the sites of the vault, whatever `RUST_LOG` says.
    for library in ["reqwest", "hyper", "hyper_util", "h2", "rustls"] {
        if let Ok(quiet) = format!("{library}=warn").parse() {
            filter = filter.add_directive(quiet);
        }
    }

    tracing_subscriber::registry()
        .with(filter)
        .with(
            tracing_subscriber::fmt::layer()
                .with_filter(transport_diagnostics::PacketWarningFilter::new()),
        )
        .init();
}
