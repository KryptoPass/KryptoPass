//! What `org.kryptopass.Vault.Fill` asks and says on screen. Accounts are
//! chosen in `AccountPicker.qml`, and choosing one is the permission to fill
//! it; the rest are Plasma notifications.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::SyncSender;
use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::{Duration, SystemTime, UNIX_EPOCH};

use kryptopass_bus::{
    Closeness, FillAccount, FillChoice, FillNotice, FillQuestion, KeptAccount, SearchOptions, Vault,
};
use kryptopass_i18n::{i18n, i18np};
use kryptopass_notify::{Notice, Notifier};

use crate::page_place::{Fields, fields_of};

const APP_ID: &str = "org.kryptopass.desktop";
/// How long the accounts stay on screen without an answer.
const PATIENCE: Duration = Duration::from_secs(60);
/// Items a search of the whole vault shows.
const MAX_FOUND: u32 = 30;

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

/// A question for `AccountPicker.qml`. Dropping `reply` dismisses it.
struct Choice {
    id: u64,
    site: String,
    accounts: Vec<Row>,
    kept: Vec<KeptRow>,
    /// It only asks to confirm its account, which is of another site.
    confirm: bool,
    /// The first account starts selected.
    first_is_likely: bool,
    fields: Option<Fields>,
    reply: SyncSender<Option<FillChoice>>,
}

#[derive(serde::Serialize)]
struct Row {
    position: usize,
    /// The item, for its icon.
    entry: String,
    name: String,
    /// Empty if it is the page's.
    address: String,
    /// The folder, and the title if two would still read the same.
    detail: String,
    title: String,
    exact: bool,
}

/// A generated password without an account yet.
#[derive(serde::Serialize)]
struct KeptRow {
    kept: String,
    icon: &'static str,
    name: String,
    address: String,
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

/// The account the user chooses, or `None` if they dismiss the question.
/// Blocks the calling thread, never the UI's.
pub fn choose_account(question: &FillQuestion) -> Option<FillChoice> {
    put(question, false)
}

/// Whether to fill the question's account, which is of another site.
pub fn confirm_other(question: &FillQuestion) -> bool {
    put(question, true) == Some(FillChoice::Listed(0))
}

fn put(question: &FillQuestion, confirm: bool) -> Option<FillChoice> {
    let fields = fields_of(question.place, question.browser_pid);
    tracing::info!(
        phase = "fill",
        placed = fields.is_some(),
        confirm,
        "accounts shown"
    );
    let (reply, answer) = std::sync::mpsc::sync_channel(1);
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    *choice() = Some(Choice {
        id,
        site: question.site.clone(),
        accounts: rows(&question.accounts),
        kept: if confirm {
            Vec::new()
        } else {
            question.kept.iter().map(kept_row).collect()
        },
        confirm,
        first_is_likely: question.first_is_likely,
        fields,
        reply,
    });
    announce();
    // Locked in between: the lock already closed the questions there were.
    if !crate::search::is_unlocked() {
        choice().take_if(|choice| choice.id == id);
        announce();
        return None;
    }
    let chosen = answer.recv_timeout(PATIENCE).ok().flatten();
    // Still there only if nobody answered; a newer question is not ours.
    if choice().take_if(|choice| choice.id == id).is_some() {
        announce();
    }
    chosen
}

/// The question on screen as JSON for QML, `null` if there is none.
pub fn choice_json() -> String {
    match choice().as_ref() {
        Some(choice) => serde_json::json!({
            "id": choice.id.to_string(),
            "site": choice.site,
            "accounts": choice.accounts,
            "kept": choice.kept,
            "confirm": choice.confirm,
            "firstIsLikely": choice.first_is_likely,
            "fields": choice.fields,
        })
        .to_string(),
        None => "null".to_owned(),
    }
}

/// The account at `position`, or none if it is negative.
pub fn answer_choice(id: &str, position: i32) {
    answer(id, usize::try_from(position).ok().map(FillChoice::Listed));
}

/// An item found with [`search`].
pub fn answer_other(id: &str, item: &str) {
    answer(id, Some(FillChoice::Other(item.to_owned())));
}

/// A password that was never confirmed.
pub fn answer_kept(id: &str, kept: &str) {
    answer(id, Some(FillChoice::Kept(kept.to_owned())));
}

fn answer(id: &str, chosen: Option<FillChoice>) {
    let answered = choice().take_if(|choice| choice.id.to_string() == id);
    if let Some(choice) = answered {
        let _ = choice.reply.try_send(chosen);
    }
}

/// Logins of the whole vault as JSON for QML, in the rows' shape. Only while a
/// question is on screen. Comes from the index: whatever is chosen is read
/// again, signed, and confirmed.
pub fn search(text: &str) -> String {
    if text.trim().is_empty() || choice().is_none() {
        return "[]".to_owned();
    }
    let options = SearchOptions {
        limit: MAX_FOUND,
        copyable: true,
        folders: true,
        kinds: false,
    };
    let found = match kryptopass_backend::bus_vault::BusVault.search(text, &options) {
        Ok(found) => found,
        Err(error) => {
            tracing::warn!(phase = "fill", ?error, "vault not searched");
            return "[]".to_owned();
        }
    };
    let rows: Vec<_> = found
        .into_iter()
        .map(|item| {
            serde_json::json!({
                "id": item.id,
                "entry": item.id,
                "name": if item.user.is_empty() { &item.title } else { &item.user },
                "address": if item.domain.is_empty() { &item.title } else { &item.domain },
                "detail": item.folder,
                "title": item.title,
                "exact": false,
            })
        })
        .collect();
    serde_json::Value::Array(rows).to_string()
}

fn kept_row(kept: &KeptAccount) -> KeptRow {
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .ok()
        .and_then(|time| i64::try_from(time.as_secs()).ok())
        .unwrap_or_default();
    let days = u32::try_from((now - kept.created) / (24 * 60 * 60)).unwrap_or_default();
    KeptRow {
        kept: kept.id.clone(),
        icon: "password-generate",
        name: if kept.user.is_empty() {
            i18n!("Generated password")
        } else {
            kept.user.clone()
        },
        address: String::new(),
        detail: if days == 0 {
            i18n!("Unconfirmed, from today")
        } else {
            i18np!(
                "Unconfirmed, from yesterday",
                "Unconfirmed, from %1 days ago",
                days
            )
        },
        title: String::new(),
        exact: false,
    }
}

/// Each account's user, and below it what tells it apart: the address if it is
/// not the page's, the folder, and the title if two would still read the same.
fn rows(accounts: &[FillAccount]) -> Vec<Row> {
    let mut rows: Vec<Row> = accounts
        .iter()
        .enumerate()
        .map(|(position, account)| {
            let exact = account.closeness == Some(Closeness::Exact);
            let named = !account.user.is_empty();
            Row {
                position,
                entry: account.id.clone(),
                name: if named { &account.user } else { &account.title }.clone(),
                address: if exact {
                    String::new()
                } else {
                    account.address.clone()
                },
                detail: account.folder.clone(),
                title: account.title.clone(),
                exact,
            }
        })
        .collect();
    let mut times: HashMap<(String, String, String), usize> = HashMap::new();
    for row in &rows {
        *times
            .entry((row.name.clone(), row.address.clone(), row.detail.clone()))
            .or_default() += 1;
    }
    for row in &mut rows {
        let repeated = times[&(row.name.clone(), row.address.clone(), row.detail.clone())] > 1;
        if repeated && row.name != row.title {
            if !row.detail.is_empty() {
                row.detail.push_str(" · ");
            }
            row.detail.push_str(&row.title);
        }
    }
    rows
}

/// Shows why nothing was filled.
pub fn tell(notice: &FillNotice) {
    let title = match notice {
        FillNotice::NoFields => i18n!("No sign-in fields on this page"),
        FillNotice::FilledFields => i18n!("The sign-in fields are not empty"),
        FillNotice::BlockedPage => i18n!("The browser does not allow filling this page"),
    };
    // Only the last one counts: repeating the gesture must not pile them up.
    close_notices();
    let Some(notifier) = notifier() else {
        return;
    };
    let shown = notifier.ask(&Notice {
        title,
        ..Notice::default()
    });
    if let Err(error) = shown {
        tracing::warn!(phase = "fill", %error, "notification not shown");
    }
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
