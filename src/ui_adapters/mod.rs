//! Thin CXX-Qt adapters that expose application use cases to QML.

pub mod app_shell;
pub mod application;
pub mod backup_controller;
pub mod browsers_controller;
pub mod contacts_controller;
pub mod entry_icons;
pub mod error_window;
pub mod generator_controller;
pub mod import_controller;
mod item_issues;
pub mod keyring_controller;
mod keyring_projection;
pub mod krunner_settings;
pub mod markdown_document;
pub(crate) mod native_ffi;
pub mod password_history_controller;
pub mod peers_controller;
pub mod search_controller;
mod secret_qr;
pub mod secrets_controller;
mod secrets_projection;
pub mod sensitive_clipboard;
pub(crate) mod synthetic_key_transfer;
