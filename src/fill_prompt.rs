//! What `org.kryptopass.Vault.Fill` asks and says on screen, as Plasma
//! notifications: pressing an account is the permission to fill it.

use std::collections::HashMap;
use std::sync::OnceLock;

use kryptopass_bus::{Closeness, FillAccount, FillNotice};
use kryptopass_i18n::{i18n, i18nc};
use kryptopass_notify::{Notice, Notifier};

const APP_ID: &str = "org.kryptopass.desktop";
/// Accounts on the first notification when they do not all fit.
const FIRST: usize = 2;
/// Accounts on each of the next ones.
const NEXT: usize = 6;
const MORE: &str = "more";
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

/// The position of the chosen account, or `None` if the user dismisses it.
pub fn choose_account(site: &str, accounts: &[FillAccount]) -> Option<usize> {
    let labels = labels(accounts);
    let mut start = 0;
    let mut room = FIRST;
    loop {
        let left = labels.len() - start;
        // A lone leftover goes straight in: "More…" would take the same room.
        let shown = if left <= room + 1 { left } else { room };
        let mut buttons: Vec<(String, String)> = labels
            .iter()
            .enumerate()
            .skip(start)
            .take(shown)
            .map(|(position, label)| (position.to_string(), label.clone()))
            .collect();
        if shown < left {
            buttons.push((MORE.into(), i18nc!("@action:button more accounts", "More…")));
        }
        let key = ask(&Notice {
            title: i18nc!("@title:notification %1 is a web site", "Fill in %1", site),
            body: String::new(),
            buttons,
        })?;
        // Only what this notification offered counts as an answer.
        if key != MORE || shown == left {
            let page = start..start + shown;
            return key.parse().ok().filter(|position| page.contains(position));
        }
        start += shown;
        room = NEXT;
    }
}

/// The account's user, plus what tells it apart: the address if it is not the
/// page's, and the folder and then the title while two would read the same.
fn labels(accounts: &[FillAccount]) -> Vec<String> {
    let mut labels: Vec<String> = accounts
        .iter()
        .map(|account| {
            let name = if account.user.is_empty() {
                &account.title
            } else {
                &account.user
            };
            match account.closeness {
                Closeness::Exact => name.clone(),
                Closeness::Related => format!("{name} · {}", account.address),
            }
        })
        .collect();
    tell_apart(&mut labels, accounts, |account| &account.folder);
    tell_apart(&mut labels, accounts, |account| &account.title);
    labels
}

/// Adds `detail` to the labels that are repeated.
fn tell_apart(
    labels: &mut [String],
    accounts: &[FillAccount],
    detail: impl Fn(&FillAccount) -> &String,
) {
    let mut times: HashMap<String, usize> = HashMap::new();
    for label in labels.iter() {
        *times.entry(label.clone()).or_default() += 1;
    }
    for (label, account) in labels.iter_mut().zip(accounts) {
        let detail = detail(account);
        if times.get(label.as_str()).is_some_and(|times| *times > 1) && !detail.is_empty() {
            *label = format!("{label} · {detail}");
        }
    }
}

/// Shows why nothing was filled. The site to search for, if the user asks.
pub fn tell(notice: &FillNotice) -> Option<String> {
    let (title, site) = match notice {
        FillNotice::NoAccounts { site } => (i18n!("No accounts for %1", site.as_str()), Some(site)),
        FillNotice::NoFields => (i18n!("No sign-in fields on this page"), None),
        FillNotice::BlockedPage => (i18n!("The browser does not allow filling this page"), None),
    };
    let buttons = site
        .map(|_| {
            let label = i18nc!("@action:button", "Search in KryptoPass");
            (SEARCH.to_owned(), label)
        })
        .into_iter()
        .collect();
    let pressed = ask(&Notice {
        title,
        body: String::new(),
        buttons,
    });
    site.filter(|_| pressed.as_deref() == Some(SEARCH)).cloned()
}

pub fn close() {
    if let Some(notifier) = notifier() {
        notifier.close_all();
    }
}
