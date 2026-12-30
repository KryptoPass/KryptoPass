//! The window that says why KryptoPass did not open.

use cxx_qt_lib::QString;
use kryptopass_backend::Exit;
use kryptopass_i18n::{Message, i18nc, ki18nc};

use crate::error::AppError;
use crate::launch;

#[cxx::bridge(namespace = "kryptopass::desktop::native")]
mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        #[namespace = ""]
        type QString = cxx_qt_lib::QString;

        include!("native/error_window.h");
        fn show_error_window(title: &QString, text: &QString, details: &QString);
    }
}

struct Words {
    /// Without the name of the program, which Qt adds.
    title: Message,
    text: Message,
}

/// Needs Qt running, and returns when the person closes the window.
pub fn show(error: &AppError) {
    // A script would wait forever for someone to close it.
    if launch::startup().separate_instance() {
        return;
    }
    let Exit::Code(code) = error.exit() else {
        return;
    };
    let Some(words) = words(error) else {
        return;
    };
    // Before the window: if it fails too, the reason is already written.
    tracing::error!(code, "Showing in a window why it did not open: {error:#}");

    let code = i18nc!("@info", "Exit code: %1", u32::from(code));
    ffi::show_error_window(
        &QString::from(&words.title.to_string()),
        &QString::from(&words.text.to_string()),
        &QString::from(&format!("{error:#}\n\n{code}")),
    );
}

/// What the person reads. The text of the error itself goes in the details.
fn words(error: &AppError) -> Option<Words> {
    match error {
        AppError::Interface(_) => Some(Words {
            title: ki18nc!("@title:window", "Could not open"),
            text: ki18nc!(
                "@info",
                "The window of KryptoPass did not load.\n\nInstall it again. If it keeps happening, report it with the details."
            ),
        }),
        AppError::Core(_) | AppError::Other(_) => Some(Words {
            title: ki18nc!("@title:window", "Closed because of an error"),
            text: ki18nc!(
                "@info",
                "Open KryptoPass again. If it keeps happening, report it with the details."
            ),
        }),
        // Without Qt there is no window, and the rest is answered where it was asked.
        AppError::Qt | AppError::Logger(_) | AppError::Launch(_) | AppError::Screenshot => None,
    }
}
