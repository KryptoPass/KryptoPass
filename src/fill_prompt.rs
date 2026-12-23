//! What `org.kryptopass.Vault.Fill` asks and says on screen. Accounts are
//! chosen in `AccountPicker.qml`, and choosing one is the permission to fill
//! it; the rest are Plasma notifications.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::SyncSender;
use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use kryptopass_bus::{Closeness, FillAccount, FillNotice};
use kryptopass_i18n::{i18n, i18nc};
use kryptopass_notify::{Notice, Notifier};

const APP_ID: &str = "org.kryptopass.desktop";
/// How long the accounts stay on screen without an answer.
const PATIENCE: Duration = Duration::from_secs(60);
const SEARCH: &str = "search";

fn notifier() -> Option<&'static Notifier> {
    static NOTIFIER: OnceLock<Option<Notifier>> = OnceLock::new();
    NOTIFIER
        .get_or_init(|| {
            Notifier::connect("KryptoPass", APP_ID)
                .inspect_err(|error| tracing::warn!(phase = "fill", %error, "no notifications"))
                .ok()
        })
        .as_ref()
}

fn ask(notice: &Notice) -> Option<String> {
    notifier()?
        .ask(notice)
        .inspect_err(|error| tracing::warn!(phase = "fill", %error, "notification not shown"))
        .ok()
        .flatten()
}

/// A question for `AccountPicker.qml`. Dropping `reply` dismisses it.
struct Choice {
    id: u64,
    site: String,
    accounts: Vec<Row>,
    reply: SyncSender<Option<usize>>,
}

#[derive(serde::Serialize)]
struct Row {
    position: usize,
    name: String,
    detail: String,
    title: String,
    exact: bool,
}

static CHOICE: Mutex<Option<Choice>> = Mutex::new(None);
static NEXT_ID: AtomicU64 = AtomicU64::new(1);

fn choice() -> MutexGuard<'static, Option<Choice>> {
    CHOICE.lock().unwrap_or_else(PoisonError::into_inner)
}

/// Tells the window that the question changed.
fn announce() {
    crate::ui_adapters::native_ffi::ffi::dispatch_bus_action("fillChoiceChanged", "");
}

/// The position of the chosen account, or `None` if the user dismisses it.
/// Blocks the calling thread, never the UI's.
pub fn choose_account(site: &str, accounts: &[FillAccount]) -> Option<usize> {
    let (reply, answer) = std::sync::mpsc::sync_channel(1);
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    *choice() = Some(Choice {
        id,
        site: site.to_owned(),
        accounts: rows(accounts),
        reply,
    });
    announce();
    let chosen = answer.recv_timeout(PATIENCE).ok().flatten();
    // Still there only if nobody answered; a newer question is not ours.
    if choice().take_if(|choice| choice.id == id).is_some() {
        announce();
    }
    chosen.filter(|position| *position < accounts.len())
}

/// The question on screen as JSON for QML, `null` if there is none.
pub fn choice_json() -> String {
    match choice().as_ref() {
        Some(choice) => serde_json::json!({
            "id": choice.id.to_string(),
            "site": choice.site,
            "accounts": choice.accounts,
        })
        .to_string(),
        None => "null".to_owned(),
    }
}

/// The account at `position`, or none if it is negative.
pub fn answer_choice(id: &str, position: i32) {
    let answered = choice().take_if(|choice| choice.id.to_string() == id);
    if let Some(choice) = answered {
        let _ = choice.reply.try_send(usize::try_from(position).ok());
    }
}

/// Each account's user, and below it what tells it apart: the address if it is
/// not the page's, the folder, and the title if two would still read the same.
fn rows(accounts: &[FillAccount]) -> Vec<Row> {
    let mut rows: Vec<Row> = accounts
        .iter()
        .enumerate()
        .map(|(position, account)| {
            let exact = account.closeness == Closeness::Exact;
            let named = !account.user.is_empty();
            Row {
                position,
                name: if named { &account.user } else { &account.title }.clone(),
                detail: [if exact { "" } else { &account.address }, &account.folder]
                    .into_iter()
                    .filter(|text| !text.is_empty())
                    .collect::<Vec<_>>()
                    .join(" · "),
                title: account.title.clone(),
                exact,
            }
        })
        .collect();
    let mut times: HashMap<(String, String), usize> = HashMap::new();
    for row in &rows {
        *times
            .entry((row.name.clone(), row.detail.clone()))
            .or_default() += 1;
    }
    for row in &mut rows {
        let repeated = times[&(row.name.clone(), row.detail.clone())] > 1;
        if repeated && row.name != row.title {
            if !row.detail.is_empty() {
                row.detail.push_str(" · ");
            }
            row.detail.push_str(&row.title);
        }
    }
    rows
}

/// Shows why nothing was filled. The site to search for, if the user asks.
pub fn tell(notice: &FillNotice) -> Option<String> {
    let (title, site) = match notice {
        FillNotice::NoAccounts { site } => (i18n!("No accounts for %1", site.as_str()), Some(site)),
        FillNotice::NoFields => (i18n!("No sign-in fields on this page"), None),
        FillNotice::FilledFields => (i18n!("The sign-in fields are not empty"), None),
        FillNotice::BlockedPage => (i18n!("The browser does not allow filling this page"), None),
    };
    let buttons = site
        .map(|_| {
            let label = i18nc!("@action:button", "Search in KryptoPass");
            (SEARCH.to_owned(), label)
        })
        .into_iter()
        .collect();
    // Only the last one counts: repeating the gesture must not pile them up.
    close_notices();
    let pressed = ask(&Notice {
        title,
        body: String::new(),
        buttons,
    });
    site.filter(|_| pressed.as_deref() == Some(SEARCH)).cloned()
}

/// Takes down whatever is on screen; a question counts as dismissed.
pub fn close() {
    if choice().take().is_some() {
        announce();
    }
    close_notices();
}

fn close_notices() {
    if let Some(notifier) = notifier() {
        notifier.close_all();
    }
}
