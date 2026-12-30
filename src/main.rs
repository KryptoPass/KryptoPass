mod app_info;
mod autostart;
mod error;
mod fill_prompt;
mod i18n;
mod interface;
mod keyring;
mod launch;
mod logger;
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
    Exit, backup, icons, import, infrastructure, key_times, password_history, process_security,
    search, storage, vault_access,
};

use anyhow::anyhow;
use cxx_qt::casting::Upcast;
use cxx_qt_lib::{QGuiApplication, QQmlApplicationEngine, QQmlEngine, QString};
use error::AppError;
use interface::{InterfaceConfig, InterfaceError};
use logger::LoggerConfig;
use std::pin::Pin;
use std::process::ExitCode;
use ui_adapters::error_window;

fn main() -> ExitCode {
    match run() {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => match error.exit() {
            Exit::Code(code) => {
                tracing::error!(code, "Fatal: {error:#}");
                ExitCode::from(code)
            }
            // The only panic of the program. The log may be what failed, so it is not used.
            Exit::Critical => panic!("{error}"),
        },
    }
}

fn run() -> Result<(), AppError> {
    logger::start(&LoggerConfig::default())?;
    process_security::prepare()?;

    let mut application = ui_adapters::application::new();
    let app = application.as_mut().ok_or(AppError::Qt)?;
    // Here and not in `main`: when this function ends, so does Qt, and there are no windows.
    open(app).inspect_err(error_window::show)
}

/// From Qt running until the person quits.
fn open(app: Pin<&mut QGuiApplication>) -> Result<(), AppError> {
    i18n::set_up_catalogs();
    // Registers KAboutData, which sets the application identity in one place.
    ui_adapters::native_ffi::ffi::initialize_desktop();
    let options = launch::process()?;
    let separate_instance = options.separate_instance();
    if !separate_instance && !ui_adapters::native_ffi::ffi::register_unique_application() {
        tracing::warn!("Could not register the single-instance D-Bus service");
    }
    ui_adapters::application::finish_desktop_registration();
    process_security::initialize()?;

    // Only the user's own instance answers the pinentry; helper instances never do.
    let _approval_server = if separate_instance {
        None
    } else {
        infrastructure::approvals::start()
    };

    let interface = InterfaceConfig::default();
    interface::set_style(&interface);

    let mut qml_engine = QQmlApplicationEngine::new();
    let mut engine = qml_engine.as_mut().ok_or(InterfaceError::Engine)?;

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
