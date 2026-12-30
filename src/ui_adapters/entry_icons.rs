//! The icons of the items for QML: where each one is, when one changed, and the
//! files of the desktop's theme that can be chosen as one.

use std::pin::Pin;

use cxx_qt::Threading;
use cxx_qt_lib::{QString, QUrl};
use kp_icons::{Host, IconRef, Kind};
use kryptopass_backend::icons;
use kryptopass_core::EntryIcon;

use super::native_ffi::ffi as native_ffi;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        include!("cxx-qt-lib/qstringlist.h");
        include!("cxx-qt-lib/qurl.h");

        type QString = cxx_qt_lib::QString;
        type QStringList = cxx_qt_lib::QStringList;
        type QUrl = cxx_qt_lib::QUrl;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        type EntryIcons = super::EntryIconsRust;

        /// Icons that came or changed: the end of the `iconSource` that shows each.
        #[qsignal]
        fn changed(self: Pin<&mut Self>, ends: &QStringList);

        /// The file of an icon of the theme; empty if the theme lacks it.
        #[qinvokable]
        #[cxx_name = "themeFile"]
        fn theme_file(self: &Self, name: &QString) -> QUrl;
    }

    impl cxx_qt::Threading for EntryIcons {}
    impl cxx_qt::Initialize for EntryIcons {}
}

#[derive(Default)]
pub struct EntryIconsRust;

impl cxx_qt::Initialize for qobject::EntryIcons {
    fn initialize(self: Pin<&mut Self>) {
        let qt_thread = self.qt_thread();
        icons::on_change(move |icons| {
            let ends: Vec<String> = icons.iter().map(end_of).collect();
            // It fails when the application is closing, and then nobody looks.
            let _ = qt_thread.queue(move |entry_icons| {
                let ends = ends.into_iter().map(QString::from).collect();
                entry_icons.changed(&ends);
            });
        });
    }
}

impl qobject::EntryIcons {
    pub fn theme_file(&self, name: &QString) -> QUrl {
        let file = native_ffi::theme_icon_file(name);
        if file.is_empty() {
            QUrl::default()
        } else {
            QUrl::from_local_file(&file)
        }
    }
}

/// What the address of an icon ends with, whatever its kind.
fn end_of(icon: &IconRef) -> String {
    let address = kp_icons::address(icon, Kind::Normal);
    let start = address
        .rmatch_indices('/')
        .nth(1)
        .map_or(0, |(position, _)| position);
    address[start..].to_owned()
}

/// The address of the icon of an item, or nothing for the one of its type.
pub(super) fn source_of(icon: Option<&EntryIcon>) -> String {
    icon.and_then(icons::reference)
        .map(|icon| kp_icons::address(&icon, Kind::Normal))
        .unwrap_or_default()
}

/// The address of the icon of a site that no item uses.
pub(super) fn source_of_site(host: &str) -> String {
    Host::parse(host)
        .map(|host| kp_icons::address(&IconRef::Site(host), Kind::Normal))
        .unwrap_or_default()
}
