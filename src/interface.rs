//! The QML interface: the style of its controls and its main window.

mod error;

pub use error::InterfaceError;

use std::pin::Pin;

use cxx_qt_lib::{QQmlApplicationEngine, QQuickStyle, QString, QUrl};

use crate::app_info::APP;
use crate::ui_adapters::application;

pub struct InterfaceConfig {
    /// For who did not choose another in `QT_QUICK_CONTROLS_STYLE`.
    pub style: String,
    pub main_window: String,
}

impl Default for InterfaceConfig {
    fn default() -> Self {
        Self {
            style: "org.kde.desktop".to_owned(),
            main_window: format!(
                "qrc:/qt/qml/{}/ui/qml/Main.qml",
                APP.desktop_file_id.replace('.', "/")
            ),
        }
    }
}

/// Before the engine exists: Qt reads the style only once.
pub fn set_style(config: &InterfaceConfig) {
    if std::env::var_os("QT_QUICK_CONTROLS_STYLE").is_none() {
        QQuickStyle::set_style(&QString::from(&config.style));
    }
}

pub fn load_main_window(
    engine: Pin<&mut QQmlApplicationEngine>,
    config: &InterfaceConfig,
) -> Result<(), InterfaceError> {
    let url = QUrl::from(config.main_window.as_str());
    application::load_main_window(engine, &url)
        .map_err(|error| InterfaceError::MainWindow(error.what().to_owned()))
}
