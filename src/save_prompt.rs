//! The notification that offers to save a login typed in the browser. It is the
//! desktop's and not the page's, so it outlives redirects and reloads.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock, PoisonError};
use std::time::Duration;

use kryptopass_bus::{KnownLogin, SaveAnswer, SaveQuestion};
use kryptopass_i18n::{i18n, i18nc};
use kryptopass_notify::{Notice, Notifier};

const APP_ID: &str = "org.kryptopass.desktop";
/// Longer than usual: the user is looking at the page that has just opened.
const SHOWN: Duration = Duration::from_secs(60);

/// Questions below this number are over.
static OVER: AtomicU64 = AtomicU64::new(0);
/// The question on screen.
static SHOWN_NUMBER: Mutex<Option<u64>> = Mutex::new(None);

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
                "edit".into(),
                i18nc!("@action:button a login before saving it", "Edit…"),
            ),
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
    let notifier = notifier()?;
    {
        let mut shown = SHOWN_NUMBER.lock().unwrap_or_else(PoisonError::into_inner);
        if question.number < OVER.load(Ordering::Acquire) {
            return None;
        }
        *shown = Some(question.number);
    }
    match notifier.ask(&notice) {
        Ok(answer) => match answer?.as_str() {
            "save" => Some(SaveAnswer::Save),
            "edit" => Some(SaveAnswer::Edit),
            "never" => Some(SaveAnswer::Never),
            _ => Some(SaveAnswer::Later),
        },
        Err(error) => {
            tracing::warn!(phase = "save", %error, "notification not shown");
            None
        }
    }
}

/// Takes down the questions numbered below `before`.
pub fn close(before: u64) {
    let mut shown = SHOWN_NUMBER.lock().unwrap_or_else(PoisonError::into_inner);
    OVER.fetch_max(before, Ordering::AcqRel);
    if shown.take_if(|number| *number < before).is_some()
        && let Some(notifier) = notifier()
    {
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
