//! The notification that offers to save a login typed in the browser. It is the
//! desktop's and not the page's, so it outlives redirects and reloads.

use std::sync::OnceLock;
use std::time::Duration;

use kryptopass_bus::{KnownLogin, SaveAnswer, SaveQuestion};
use kryptopass_i18n::{i18n, i18nc};
use kryptopass_notify::{Notice, Notifier};

const APP_ID: &str = "org.kryptopass.desktop";
/// Longer than usual: the user is looking at the page that has just opened.
const SHOWN: Duration = Duration::from_secs(60);

/// Its own, so that a fill does not take the offer down.
fn notifier() -> Option<&'static Notifier> {
    static NOTIFIER: OnceLock<Option<Notifier>> = OnceLock::new();
    NOTIFIER
        .get_or_init(|| {
            Notifier::connect("KryptoPass", APP_ID)
                .inspect_err(|error| tracing::warn!(phase = "save", %error, "no notifications"))
                .ok()
        })
        .as_ref()
}

/// Blocks until the user answers, or `None` if nobody does.
pub fn ask(question: &SaveQuestion) -> Option<SaveAnswer> {
    let site = question.site.as_str();
    let (title, save) = match question.known {
        Some(KnownLogin::Changed { .. }) => (
            i18n!("Update the password for %1?", site),
            i18nc!("@action:button save a login", "Update"),
        ),
        _ => (
            i18n!("Save the login for %1?", site),
            i18nc!("@action:button save a login", "Save"),
        ),
    };
    let notice = Notice {
        title,
        body: question.user.clone(),
        buttons: vec![
            ("save".into(), save),
            (
                "later".into(),
                i18nc!("@action:button save a login", "Later"),
            ),
            (
                "never".into(),
                i18nc!("@action:button save a login", "Never"),
            ),
        ],
        shown: Some(SHOWN),
    };
    match notifier()?.ask(&notice) {
        Ok(answer) => match answer?.as_str() {
            "save" => Some(SaveAnswer::Save),
            "never" => Some(SaveAnswer::Never),
            _ => Some(SaveAnswer::Later),
        },
        Err(error) => {
            tracing::warn!(phase = "save", %error, "notification not shown");
            None
        }
    }
}

pub fn close() {
    if let Some(notifier) = notifier() {
        notifier.close_all();
    }
}

pub fn tell_failed() {
    let Some(notifier) = notifier() else {
        return;
    };
    let shown = notifier.ask(&Notice {
        title: i18n!("The login was not saved"),
        ..Notice::default()
    });
    if let Err(error) = shown {
        tracing::warn!(phase = "save", %error, "notification not shown");
    }
}
