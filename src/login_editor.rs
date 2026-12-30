//! The login that `SavedLoginPanel.qml` shows for the user to correct, from the
//! notification that says it was saved or that offers to save it.

use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::mpsc::SyncSender;
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::Duration;

use kryptopass_bus::{LoginDraft, LoginEdit};
use zeroize::Zeroizing;

/// The user may go and look for what is missing.
const PATIENCE: Duration = Duration::from_secs(600);

/// Dropping `reply` leaves the login as it was.
struct Asked {
    id: u64,
    json: Zeroizing<String>,
    reply: SyncSender<Option<LoginEdit>>,
}

static ASKED: Mutex<Option<Asked>> = Mutex::new(None);
static NEXT_ID: AtomicU64 = AtomicU64::new(1);

fn asked() -> MutexGuard<'static, Option<Asked>> {
    ASKED.lock().unwrap_or_else(PoisonError::into_inner)
}

fn announce() {
    crate::ui_adapters::native_ffi::ffi::dispatch_bus_action("loginEditChanged", "");
}

/// Blocks the calling thread, never the UI's.
pub fn ask(draft: &LoginDraft) -> Option<LoginEdit> {
    let id = NEXT_ID.fetch_add(1, Ordering::Relaxed);
    let json = Zeroizing::new(
        serde_json::json!({
            "id": id.to_string(),
            "site": draft.site,
            "user": draft.user,
            "password": draft.password.as_str(),
            "saved": draft.saved,
        })
        .to_string(),
    );
    let (reply, answer) = std::sync::mpsc::sync_channel(1);
    *asked() = Some(Asked { id, json, reply });
    announce();
    // Locked in between: the lock already closed the one there was.
    if draft.saved && !crate::search::is_unlocked() {
        close();
        return None;
    }
    let answer = answer.recv_timeout(PATIENCE).ok().flatten();
    // Still there only if nobody answered; a newer one is not ours.
    if asked().take_if(|asked| asked.id == id).is_some() {
        announce();
    }
    answer
}

/// The login on screen as JSON for QML, `null` if there is none.
pub fn draft_json() -> Zeroizing<String> {
    asked().as_ref().map_or_else(
        || Zeroizing::new("null".to_owned()),
        |asked| asked.json.clone(),
    )
}

/// An empty `password` leaves it as it was.
pub fn answer(id: &str, user: &str, password: &str) {
    let Some(asked) = asked().take_if(|asked| asked.id.to_string() == id) else {
        return;
    };
    let edit = (!password.is_empty()).then(|| LoginEdit {
        user: user.to_owned(),
        password: Zeroizing::new(password.to_owned()),
    });
    let _ = asked.reply.try_send(edit);
}

pub fn close() {
    if asked().take().is_some() {
        announce();
    }
}
