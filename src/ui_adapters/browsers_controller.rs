use std::io;
use std::pin::Pin;

use cxx_qt::CxxQtType;
use cxx_qt_lib::QString;
use kryptopass_browsers::{self as browsers, Browser, Package};
use kryptopass_i18n::i18n;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        /// The KryptoPass extension in each browser of this user.
        #[qobject]
        #[qml_element]
        /// False when the extension, a separate package, is not installed.
        #[qproperty(bool, available, READ, CONSTANT)]
        /// `[{id, name, icon, state}]`; the states are `kp-browsers`' own.
        #[qproperty(QString, browsers_json, cxx_name = "browsersJson", READ, NOTIFY)]
        #[qproperty(QString, error_message, cxx_name = "errorMessage", READ, NOTIFY)]
        type BrowsersController = super::BrowsersControllerRust;

        #[qinvokable]
        fn refresh(self: Pin<&mut Self>);

        #[qinvokable]
        fn install(self: Pin<&mut Self>, browser: &QString);

        #[qinvokable]
        fn remove(self: Pin<&mut Self>, browser: &QString);
    }
}

pub struct BrowsersControllerRust {
    available: bool,
    browsers_json: QString,
    error_message: QString,
    package: Option<Package>,
}

impl Default for BrowsersControllerRust {
    fn default() -> Self {
        let package = crate::vault_bus::installed_bin_dir()
            .and_then(|directory| Package::installed(&directory));
        if let (Some(package), Some(config)) = (&package, browsers::config_directory())
            && let Err(error) = package.refresh(&config)
        {
            tracing::warn!(phase = "browsers", stage = "refresh", %error, "extension not updated");
        }
        Self {
            available: package.is_some(),
            browsers_json: QString::from("[]"),
            error_message: QString::default(),
            package,
        }
    }
}

impl BrowsersControllerRust {
    fn describe(&self) -> String {
        let (Some(package), Some(config)) = (&self.package, browsers::config_directory()) else {
            return "[]".into();
        };
        let rows: Vec<_> = browsers::installed()
            .map(|browser| {
                serde_json::json!({
                    "id": browser.id,
                    "name": browser.name,
                    "icon": browser.icon,
                    "state": package.state(browser, &config),
                })
            })
            .collect();
        serde_json::Value::from(rows).to_string()
    }
}

impl qobject::BrowsersController {
    pub fn refresh(mut self: Pin<&mut Self>) {
        let json = QString::from(self.describe());
        if self.browsers_json() != &json {
            self.as_mut().rust_mut().browsers_json = json;
            self.as_mut().browsers_json_changed();
        }
    }

    pub fn install(self: Pin<&mut Self>, browser: &QString) {
        self.change(browser, "install", Package::install);
    }

    pub fn remove(self: Pin<&mut Self>, browser: &QString) {
        self.change(browser, "remove", Package::remove);
    }

    fn change(
        mut self: Pin<&mut Self>,
        browser: &QString,
        stage: &str,
        apply: fn(&Package, &Browser, &std::path::Path) -> io::Result<()>,
    ) {
        let (Some(package), Some(browser), Some(config)) = (
            &self.package,
            browsers::find(&String::from(browser)),
            browsers::config_directory(),
        ) else {
            tracing::warn!(phase = "browsers", stage, "nothing to change");
            return;
        };
        let message = match apply(package, browser, &config) {
            Ok(()) => {
                tracing::info!(
                    phase = "browsers",
                    stage,
                    browser = browser.id,
                    "extension changed"
                );
                QString::default()
            }
            Err(error) => {
                tracing::warn!(phase = "browsers", stage, browser = browser.id, %error, "extension not changed");
                QString::from(i18n!("The browser's folder could not be written."))
            }
        };
        if self.error_message() != &message {
            self.as_mut().rust_mut().error_message = message;
            self.as_mut().error_message_changed();
        }
        self.refresh();
    }
}
