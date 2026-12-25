//! What `org.kryptopass.Vault.Fill` asks and says on screen. Accounts are
//! chosen in `AccountPicker.qml`, and choosing one is the permission to fill
//! it; the rest are Plasma notifications.

use std::collections::HashMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::SyncSender;
use std::sync::{Mutex, MutexGuard, OnceLock, PoisonError};
use std::time::Duration;

use kryptopass_bus::{
    Closeness, FieldPlace, FillAccount, FillChoice, FillNotice, FillQuestion, SearchOptions, Vault,
};
use kryptopass_i18n::i18n;
use kryptopass_kwin::{Rect, WindowPlace, window_of};
use kryptopass_notify::{Notice, Notifier};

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
    /// It only asks to confirm its account, which is of another site.
    confirm: bool,
    /// The first account starts selected.
    first_is_likely: bool,
    fields: Option<Fields>,
    reply: SyncSender<Option<FillChoice>>,
}

/// The page's fields on the desktop, and the screen they are on.
#[derive(serde::Serialize)]
struct Fields {
    x: f64,
    y: f64,
    width: f64,
    height: f64,
    screen: Screen,
}

#[derive(serde::Serialize)]
struct Screen {
    x: f64,
    y: f64,
    width: f64,
    height: f64,
}

#[derive(serde::Serialize)]
struct Row {
    position: usize,
    name: String,
    /// Empty if it is the page's.
    address: String,
    /// The folder, and the title if two would still read the same.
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
    let fields = question
        .place
        .and_then(|place| on_screen(place, window_of(question.browser_pid)?));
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

/// Adds where the fields are inside the browser's view to where its window is.
/// The view ends at the bottom right of the window: the toolbar is above it
/// and vertical tabs, if any, on its left.
fn on_screen(place: FieldPlace, window: WindowPlace) -> Option<Fields> {
    let Rect {
        x,
        y,
        width,
        height,
    } = window.content;
    let (left, top) = (width - place.view_width, height - place.view_height);
    // Another window, or one drawn at another scale.
    if left < -2.0 || top < -2.0 {
        return None;
    }
    Some(Fields {
        x: x + left + place.x,
        y: y + top + place.y,
        width: place.width,
        height: place.height,
        screen: Screen {
            x: window.screen.x,
            y: window.screen.y,
            width: window.screen.width,
            height: window.screen.height,
        },
    })
}

/// The question on screen as JSON for QML, `null` if there is none.
pub fn choice_json() -> String {
    match choice().as_ref() {
        Some(choice) => serde_json::json!({
            "id": choice.id.to_string(),
            "site": choice.site,
            "accounts": choice.accounts,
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
