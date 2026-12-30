//! The QML interface: the style of its controls and its main window.

mod error;

pub use error::InterfaceError;

use std::pin::Pin;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};

use cxx_qt_lib::{QQmlApplicationEngine, QQuickStyle, QString, QUrl};

use crate::app_info::APP;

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
    mut engine: Pin<&mut QQmlApplicationEngine>,
    config: &InterfaceConfig,
) -> Result<(), InterfaceError> {
    let failed = Arc::new(AtomicBool::new(false));
    let seen = Arc::clone(&failed);
    // Listens until the end of this function, which is when the loading ends.
    let _listening = engine
        .as_mut()
        .on_object_creation_failed(move |_, _| seen.store(true, Ordering::Relaxed));
    engine.load(&QUrl::from(config.main_window.as_str()));
    if failed.load(Ordering::Relaxed) {
        Err(InterfaceError::MainWindow)
    } else {
        Ok(())
    }
}
