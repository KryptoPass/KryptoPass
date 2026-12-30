//! What `org.kryptopass.Vault.NewPassword` asks and says on screen. The
//! password is made and accepted in `NewPasswordPanel.qml`; that another one
//! was written is said beside the fields, without taking the keyboard, and the
//! rest are Plasma notifications.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::SyncSender;
use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use kryptopass_bus::{
    PasswordAnswer, PasswordChoices, PasswordNotice, PasswordQuestion, PasswordUse,
};
use kryptopass_i18n::{i18n, i18nc, i18np};
use kryptopass_notify::{Notice, Notifier};
use zeroize::Zeroizing;

use crate::page_place::fields_of;

const APP_ID: &str = "org.kryptopass.desktop";
/// Longer than for an account: the choices may take a while.
const PATIENCE: Duration = Duration::from_secs(300);
/// For the question that nobody is waiting for.
const SHOWN: Duration = Duration::from_secs(120);

/// A question for `NewPasswordPanel.qml`. Dropping `reply` dismisses it.
struct Asked {
    id: u64,
    json: String,
    reply: SyncSender<Option<PasswordAnswer>>,
}

static ASKED: Mutex<Option<Asked>> = Mutex::new(None);
static SAID: Mutex<String> = Mutex::new(String::new());
static NEXT_ID: AtomicU64 = AtomicU64::new(1);

fn asked() -> MutexGuard<'static, Option<Asked>> {
    ASKED.lock().unwrap_or_else(PoisonError::into_inner)
}

fn dispatch(action: &str) {
    crate::ui_adapters::native_ffi::ffi::dispatch_bus_action(action, "");
}

/// The password the user accepts, or `None` if they dismiss it. Blocks the
/// calling thread, never the UI's.
pub fn ask(question: &PasswordQuestion) -> Option<PasswordAnswer> {
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    let fields = fields_of(question.place, question.browser_pid);
    tracing::info!(
        phase = "password",
        placed = fields.is_some(),
        adjusting = question.adjusting,
        "password shown"
    );
    let accounts: Vec<_> = question
        .accounts
        .iter()
        .map(|account| {
            serde_json::json!({
                "label": if account.user.is_empty() { &account.title } else { &account.user },
                "detail": account.folder,
                "entry": account.id,
            })
        })
        .collect();
    let json = serde_json::json!({
        "id": id.to_string(),
        "use": match question.purpose {
            PasswordUse::Create => "create",
            PasswordUse::Change => "change",
            PasswordUse::Reset => "reset",
        },
        "site": question.site,
        // Whose known rules to follow.
        "address": if question.known_rules { &question.origin } else { "" },
        "user": question.user,
        "users": question.users,
        "accounts": accounts,
        "other": question.other,
        "rules": question.page.rules,
        "excluded": question.page.excluded,
        "choices": question.choices,
        "adjusting": question.adjusting,
        "refused": question.refused,
        "fields": fields,
    })
    .to_string();
    let (reply, answer) = std::sync::mpsc::sync_channel(1);
    *asked() = Some(Asked { id, json, reply });
    dispatch("newPasswordChanged");
    // Locked in between: the lock already closed the questions there were.
    if !crate::search::is_unlocked() {
        close();
        return None;
    }
    let answer = answer.recv_timeout(PATIENCE).ok().flatten();
    // Still there only if nobody answered; a newer question is not ours.
    if asked().take_if(|asked| asked.id == id).is_some() {
        dispatch("newPasswordChanged");
    }
    answer
}

/// The question on screen as JSON for QML, `null` if there is none.
pub fn question_json() -> String {
    asked()
        .as_ref()
        .map_or_else(|| "null".to_owned(), |asked| asked.json.clone())
}

/// `value` is empty if the user dismissed it, `account` negative if it is for
/// a new one, whose `user` may be empty.
pub fn answer(id: &str, value: &str, user: &str, account: i32, choices: &str) {
    let Some(asked) = asked().take_if(|asked| asked.id.to_string() == id) else {
        return;
    };
    let answer = (!value.is_empty()).then(|| PasswordAnswer {
        password: Zeroizing::new(value.to_owned()),
        user: user.to_owned(),
        account: usize::try_from(account).ok(),
        choices: serde_json::from_str(choices).unwrap_or_else(|error| {
            tracing::warn!(phase = "password", %error, "choices not understood");
            PasswordChoices::default()
        }),
    });
    let _ = asked.reply.try_send(answer);
}

pub fn close() {
    if asked().take().is_some() {
        dispatch("newPasswordChanged");
    }
}

fn notifier() -> Option<&'static Notifier> {
    static NOTIFIER: OnceLock<Option<Notifier>> = OnceLock::new();
    NOTIFIER
        .get_or_init(|| {
            Notifier::connect("KryptoPass", APP_ID)
                .inspect_err(|error| tracing::warn!(phase = "password", %error, "no notifications"))
                .ok()
        })
        .as_ref()
}

fn notify(notice: &Notice) -> Option<String> {
    notifier()?.ask(notice).unwrap_or_else(|error| {
        tracing::warn!(phase = "password", %error, "notification not shown");
        None
    })
}

pub fn tell(notice: &PasswordNotice) {
    match notice {
        PasswordNotice::Adjusted {
            site,
            min,
            max,
            place,
            browser_pid,
        } => {
            let text = match (min, max) {
                (_, Some(max)) => i18np!(
                    "Password changed: at most %1 character",
                    "Password changed: at most %1 characters",
                    *max
                ),
                (Some(min), None) => i18np!(
                    "Password changed: at least %1 character",
                    "Password changed: at least %1 characters",
                    *min
                ),
                (None, None) => i18n!("Password changed to what %1 asks for", site),
            };
            let said = serde_json::json!({
                "id": NEXT_ID.fetch_add(1, Ordering::Relaxed).to_string(),
                "text": text,
                "fields": fields_of(*place, *browser_pid),
            });
            *SAID.lock().unwrap_or_else(PoisonError::into_inner) = said.to_string();
            dispatch("passwordAdjusted");
        }
        PasswordNotice::NotSaved { site } => {
            notify(&Notice {
                title: i18n!("The password for %1 is not in the vault yet", site),
                body: i18n!(
                    "KryptoPass keeps it and will offer it the next time you sign in there."
                ),
                ..Notice::default()
            });
        }
    }
}

/// Says that it is in the vault. Blocks; whether the user wants to correct it.
pub fn saved(site: &str, user: &str) -> bool {
    let unnamed = user.is_empty();
    let answer = notify(&Notice {
        title: i18n!("Password saved for %1", site),
        body: if unnamed {
            i18n!("Without a username or email.")
        } else {
            user.to_owned()
        },
        buttons: vec![(
            "edit".into(),
            if unnamed {
                i18nc!("@action:button to a login just saved", "Add Username…")
            } else {
                i18nc!("@action:button a login just saved", "Edit…")
            },
        )],
        // Something is missing: time to notice it.
        shown: unnamed.then_some(SHOWN),
    });
    answer.as_deref() == Some("edit")
}

/// What was said last, `{id, text, fields}`.
pub fn said_json() -> String {
    SAID.lock().unwrap_or_else(PoisonError::into_inner).clone()
}

/// Whether a password whose end is unknown is worth saving. Blocks.
pub fn confirm(site: &str, user: &str) -> Option<bool> {
    let answer = notify(&Notice {
        title: i18n!("Did %1 accept the new password?", site),
        body: user.to_owned(),
        buttons: vec![
            (
                "save".into(),
                i18nc!(
                    "@action:button the website accepted the password",
                    "Yes, Save It"
                ),
            ),
            (
                "forget".into(),
                i18nc!(
                    "@action:button the website did not accept it",
                    "No, Discard It"
                ),
            ),
        ],
        shown: Some(SHOWN),
    })?;
    match answer.as_str() {
        "save" => Some(true),
        "forget" => Some(false),
        _ => None,
    }
}

/// Says once, now that the vault is open, which passwords did not reach it:
/// their question went away with the lock or with the application.
pub fn remind() {
    let started = std::thread::Builder::new()
        .name("unsaved-passwords".into())
        .spawn(|| match crate::password_history::untold() {
            Ok(addresses) if !addresses.is_empty() => {
                if tell_unsaved(addresses) {
                    dispatch("showUnsavedPasswords");
                }
            }
            Ok(_) => {}
            Err(error) => {
                tracing::warn!(phase = "password", error = %format!("{error:#}"), "history not read");
            }
        });
    if let Err(error) = started {
        tracing::warn!(phase = "password", %error, "unsaved passwords not checked");
    }
}

/// Whether the user wants to see them. Blocks.
fn tell_unsaved(mut addresses: Vec<String>) -> bool {
    let count = u32::try_from(addresses.len()).unwrap_or(u32::MAX);
    let mut seen = std::collections::HashSet::new();
    addresses.retain(|address| !address.is_empty() && seen.insert(address.clone()));
    let answer = notify(&Notice {
        title: i18np!(
            "You have %1 unsaved password",
            "You have %1 unsaved passwords",
            count
        ),
        body: addresses.join(", "),
        buttons: vec![(
            "show".into(),
            i18nc!("@action:button the passwords that are not saved", "Show"),
        )],
        shown: Some(SHOWN),
    });
    answer.as_deref() == Some("show")
}
