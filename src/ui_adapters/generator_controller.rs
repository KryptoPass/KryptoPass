//! The password generator window. The rules, the profiles and the catalog of
//! websites are in `kp-generator` and `kp-generator-catalog`; here they are
//! only put into words.

use std::num::NonZeroU32;
use std::pin::Pin;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::{QString, QStringList};
use kryptopass_bus::PageRules;
use kryptopass_generator::rand_core::OsRng;
use kryptopass_generator::{
    AnalysisResult, BudgetLimit, CharacterClass, Conflict, ConflictKind, ConflictOrigin,
    GeneratedSecret, Plan, PlanSize, ProfileKind, Strength, generate,
};
use kryptopass_generator_catalog::{Analysis, ProfileEntry, Profiles, Request, Sites};
use kryptopass_i18n::{i18n, i18nc, i18np};
use serde::Deserialize;
use zeroize::Zeroizing;

use super::native_ffi::ffi as native_ffi;

/// The one for any language.
const DEFAULT_PROFILE: &str = "password";
/// Of UTF-8. bcrypt, which many websites keep passwords with, reads no more.
const BCRYPT_BYTES: usize = 72;

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("cxx-qt-lib/qstringlist.h");
        type QStringList = cxx_qt_lib::QStringList;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        /// Generates passwords, passphrases and PINs. It needs no vault.
        #[qobject]
        #[qml_element]
        /// `[{id, label, kind}]`, the user's language first; `[]` until `prepare`.
        #[qproperty(QString, profiles_json, cxx_name = "profilesJson", READ, NOTIFY)]
        /// `{kind, profiles}`: the kind generated last and the id of the
        /// profile used last for each kind, if there is one.
        #[qproperty(QString, last_json, cxx_name = "lastJson", READ, NOTIFY)]
        /// A value for `analysisJson`; empty if nothing can be generated.
        #[qproperty(QString, secret, READ, NOTIFY)]
        /// Some websites ignore the end of a password like `secret`.
        #[qproperty(bool, overlong, READ, NOTIFY)]
        /// `{usable, reduced, size, bits, strength, site, message, asks,
        /// profile, lettersInDoubt}`; `profile`, the one used, which is the common one
        /// where the website seems to take no other letters; `asks`, what the website does, followed or not, is of `page_limits`.
        #[qproperty(QString, analysis_json, cxx_name = "analysisJson", READ, NOTIFY)]
        type GeneratorController = super::GeneratorControllerRust;

        /// Reads the profiles and the last choices.
        #[qinvokable]
        fn prepare(self: Pin<&mut Self>);

        /// Generates for `{profile, size, without, addresses, followSite, ownLetters}` and,
        /// for a page on screen, `{excluded, page: {site, rules, excluded}}`.
        /// Until it ends, the properties are still for an earlier request.
        #[qinvokable]
        fn request(self: Pin<&mut Self>, request_json: &QString);

        /// Another value like the last one.
        #[qinvokable]
        fn another(self: Pin<&mut Self>);

        /// The user keeps the last value: its profile is offered first next
        /// time.
        #[qinvokable]
        fn accept(self: Pin<&mut Self>);

        /// Puts the last value in the history, for the item being edited; `item`
        /// is empty if it is new. A web page's goes there by another way.
        #[qinvokable]
        fn remember(self: &Self, addresses: &QStringList, item: &QString);

        /// Forgets the value.
        #[qinvokable]
        fn clear(self: Pin<&mut Self>);
    }

    impl cxx_qt::Threading for GeneratorController {}
}

#[derive(Default)]
pub struct GeneratorControllerRust {
    profiles_json: QString,
    last_json: QString,
    secret: QString,
    overlong: bool,
    analysis_json: QString,
    /// Where `secret` comes from, with the profile.
    plan: Option<(Plan, String)>,
    running: bool,
    /// The latest request made while another was running. Those in between
    /// are skipped: a slider makes many.
    next: Option<Choices>,
    /// Grows with each `clear`, which leaves a running request without use.
    session: u64,
}

/// What the window has on screen.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Choices {
    profile: String,
    /// 0 for the one of the profile.
    size: u32,
    without: Vec<String>,
    /// Those of the item.
    addresses: Vec<String>,
    follow_site: bool,
    /// The letters of the language, though the website may not take them.
    #[serde(default)]
    own_letters: bool,
    /// Characters the user does not want.
    #[serde(default)]
    excluded: String,
    #[serde(default)]
    page: Option<OpenPage>,
}

/// What a page on screen asks for, if its site has no known rules.
#[derive(Deserialize)]
struct OpenPage {
    site: String,
    rules: String,
    excluded: String,
}

/// What a request gives.
struct Outcome {
    json: String,
    generated: Option<(Plan, String, GeneratedSecret)>,
}

impl qobject::GeneratorController {
    pub fn prepare(mut self: Pin<&mut Self>) {
        if self.profiles_json().is_empty() {
            let profiles = profiles_json(&crate::vault_access::language());
            self.as_mut().rust_mut().profiles_json = QString::from(profiles);
            self.as_mut().profiles_json_changed();
        }
        let last = QString::from(last_json());
        if self.last_json() != &last {
            self.as_mut().rust_mut().last_json = last;
            self.as_mut().last_json_changed();
        }
    }

    pub fn request(mut self: Pin<&mut Self>, request_json: &QString) {
        match serde_json::from_str(&String::from(request_json)) {
            Ok(choices) if self.running => self.as_mut().rust_mut().next = Some(choices),
            Ok(choices) => self.run(choices),
            Err(error) => {
                tracing::warn!(phase = "generator", stage = "request", %error, "generator request not understood");
            }
        }
    }

    fn run(mut self: Pin<&mut Self>, choices: Choices) {
        self.as_mut().rust_mut().running = true;
        let session = self.session;
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            move || choices.generate(),
            move |mut controller, outcome| {
                controller.as_mut().rust_mut().running = false;
                if controller.session == session {
                    controller.as_mut().publish(outcome);
                }
                if let Some(next) = controller.as_mut().rust_mut().next.take() {
                    controller.run(next);
                }
            },
        );
    }

    fn publish(mut self: Pin<&mut Self>, outcome: Outcome) {
        let (plan, secret) = match outcome.generated {
            Some((plan, profile, secret)) => (Some((plan, profile)), Some(secret)),
            None => (None, None),
        };
        {
            let mut state = self.as_mut().rust_mut();
            state.plan = plan;
            state.analysis_json = QString::from(outcome.json);
        }
        self.as_mut().hold(secret.as_ref());
        self.as_mut().analysis_json_changed();
    }

    fn hold(mut self: Pin<&mut Self>, secret: Option<&GeneratedSecret>) {
        let text = secret.map_or("", |secret| secret.as_str());
        {
            let mut state = self.as_mut().rust_mut();
            state.secret = QString::from(text);
            state.overlong = text.len() > BCRYPT_BYTES;
        }
        self.as_mut().secret_changed();
        self.as_mut().overlong_changed();
    }

    pub fn another(mut self: Pin<&mut Self>) {
        let Some((plan, _)) = &self.plan else {
            return;
        };
        let secret = draw(plan);
        if secret.is_some() {
            self.as_mut().hold(secret.as_ref());
        }
    }

    pub fn accept(self: Pin<&mut Self>) {
        if let Some((plan, profile)) = &self.plan {
            let kind = kind_name(plan.kind());
            native_ffi::set_generator_profile(&kind.into(), &QString::from(profile));
            if plan.kind() == ProfileKind::Password {
                crate::vault_bus::set_password_profile(profile.clone());
            }
        }
    }

    pub fn remember(&self, addresses: &QStringList, item: &QString) {
        let password = Zeroizing::new(String::from(&self.secret));
        if password.is_empty() {
            return;
        }
        let addresses: Vec<String> = addresses.iter().map(String::from).collect();
        let item = Some(String::from(item)).filter(|item| !item.is_empty());
        std::thread::spawn(move || {
            if let Err(error) = crate::password_history::add_from_window(password, &addresses, item)
            {
                tracing::warn!(phase = "generator", error = %format!("{error:#}"), "password not in the history");
            }
        });
    }

    pub fn clear(mut self: Pin<&mut Self>) {
        {
            let mut state = self.as_mut().rust_mut();
            state.session = state.session.wrapping_add(1);
            state.next = None;
        }
        self.publish(Outcome {
            json: String::new(),
            generated: None,
        });
    }
}

fn draw(plan: &Plan) -> Option<GeneratedSecret> {
    generate(plan, &mut OsRng)
        .inspect_err(|error| {
            tracing::warn!(phase = "generator", stage = "draw", %error, "nothing generated");
        })
        .ok()
}

impl Choices {
    fn generate(self) -> Outcome {
        let sites = Sites::built_in();
        let address = self
            .addresses
            .into_iter()
            .find(|address| sites.find_address(address).is_some());
        // Also when its rules are not followed, to be able to follow them.
        let known = address
            .as_deref()
            .and_then(|address| sites.find_address(address));
        let page = self.page.and_then(|page| {
            let read = PageRules {
                rules: page.rules,
                excluded: page.excluded,
            };
            Some((page.site, read.policy()?))
        });
        let (site, policy) = match (known, page) {
            (Some(known), _) => (known.domain.to_owned(), Some(known.policy)),
            (None, Some((site, policy))) => (site, Some(policy)),
            (None, None) => (String::new(), None),
        };
        let asks = policy.as_ref().map(crate::page_limits::to_json);
        // What is known of a website may be wrong. Until the user says that they
        // want the letters of their language anyway, it takes the common ones.
        let loses_letters = self.follow_site
            && policy.as_ref().is_some_and(|policy| {
                Profiles::built_in()
                    .get(&self.profile)
                    .is_some_and(|entry| entry.loses_letters(policy))
            });
        let chosen = self.profile;
        let used = if loses_letters && !self.own_letters {
            DEFAULT_PROFILE.to_owned()
        } else {
            chosen.clone()
        };
        let mut request = Request {
            profile: used,
            size: NonZeroU32::new(self.size),
            without: self
                .without
                .iter()
                .filter_map(|class| class_named(class))
                .collect(),
            excluded: self.excluded,
            address: address.filter(|_| self.follow_site),
            rules: policy.filter(|_| self.follow_site),
            own_letters: self.own_letters,
        };
        let Ok(analysis) = request.analyze(Profiles::built_in(), sites) else {
            tracing::warn!(phase = "generator", profile = %request.profile, "unknown generator profile");
            return Outcome {
                json: "{}".into(),
                generated: None,
            };
        };
        let mut message = message(&analysis, &site);
        let reduced = matches!(analysis.result, AnalysisResult::Degraded { .. });
        let plan = match analysis.result {
            AnalysisResult::Ready(plan) => Some(plan),
            // The window says why it is weaker beside it.
            AnalysisResult::Degraded { alternative, .. } => Some(alternative),
            AnalysisResult::Impossible(_) | AnalysisResult::BudgetExceeded(_) => None,
        };
        let generated = plan.and_then(|plan| {
            let secret = draw(&plan);
            if secret.is_none() {
                message = i18n!("The password could not be generated.");
            }
            // What the user chose is what is remembered.
            Some((plan, chosen, secret?))
        });
        let plan = generated.as_ref().map(|(plan, ..)| plan);
        let size = match plan {
            Some(plan) => size_of(plan),
            // The one that was not possible, to choose another from there.
            None => request.size.map_or_else(
                || {
                    request.address = None;
                    request.rules = None;
                    own_size(&request)
                },
                NonZeroU32::get,
            ),
        };
        let json = serde_json::json!({
            "usable": plan.is_some(),
            "reduced": reduced,
            "size": size,
            "bits": plan.map_or(0.0, |plan| plan.entropy_bits().floor()),
            "strength": plan.and_then(Plan::strength).map_or("", strength_name),
            "site": site,
            "message": message,
            "asks": asks,
            "profile": request.profile,
            "lettersInDoubt": loses_letters && self.own_letters,
        });
        Outcome {
            json: json.to_string(),
            generated,
        }
    }
}

fn size_of(plan: &Plan) -> u32 {
    match plan.size() {
        PlanSize::Characters(size) | PlanSize::Words(size) => size,
    }
}

/// What `request` gives by itself, or 0.
fn own_size(request: &Request) -> u32 {
    match request.analyze(Profiles::built_in(), Sites::built_in()) {
        Ok(Analysis {
            result: AnalysisResult::Ready(plan),
            ..
        }) => size_of(&plan),
        _ => 0,
    }
}

fn strength_name(strength: Strength) -> &'static str {
    match strength {
        Strength::Weak => "weak",
        Strength::Fair => "fair",
        Strength::Strong => "strong",
        Strength::VeryStrong => "veryStrong",
    }
}

/// The last choices, without the profiles that are gone.
fn last_json() -> String {
    let profiles: serde_json::Map<_, _> = [
        ProfileKind::Password,
        ProfileKind::Passphrase,
        ProfileKind::Pin,
    ]
    .into_iter()
    .map(kind_name)
    .filter_map(|kind| {
        let id = String::from(&native_ffi::generator_profile(&kind.into()));
        Profiles::built_in().get(&id)?;
        Some((kind.to_owned(), id.into()))
    })
    .collect();
    serde_json::json!({
        "kind": String::from(&native_ffi::generator_kind()),
        "profiles": profiles,
    })
    .to_string()
}

fn class_named(name: &str) -> Option<CharacterClass> {
    match name {
        "lowercase" => Some(CharacterClass::Lowercase),
        "uppercase" => Some(CharacterClass::Uppercase),
        "digits" => Some(CharacterClass::Digits),
        "symbols" => Some(CharacterClass::Symbols),
        _ => None,
    }
}

/// Those for any language, those of `language` and then the rest.
fn profiles_json(language: &str) -> String {
    let profiles = Profiles::built_in();
    let own: Vec<&str> = profiles
        .for_locale(language)
        .map(ProfileEntry::id)
        .collect();
    let mut entries: Vec<&ProfileEntry> = profiles.iter().collect();
    entries.sort_by_key(|entry| {
        let place = match entry.language() {
            None => 0,
            Some(_) if own.contains(&entry.id()) => 1,
            Some(_) => 2,
        };
        let kind = match entry.profile().kind() {
            ProfileKind::Password => 0,
            ProfileKind::Passphrase => 1,
            ProfileKind::Pin => 2,
        };
        (place, kind)
    });
    let rows: Vec<_> = entries
        .into_iter()
        .map(|entry| {
            serde_json::json!({
                "id": entry.id(),
                "label": label(entry),
                "kind": kind_name(entry.profile().kind()),
            })
        })
        .collect();
    serde_json::Value::from(rows).to_string()
}

fn kind_name(kind: ProfileKind) -> &'static str {
    match kind {
        ProfileKind::Password => "password",
        ProfileKind::Passphrase => "passphrase",
        ProfileKind::Pin => "pin",
    }
}

fn label(entry: &ProfileEntry) -> String {
    if entry.id() == DEFAULT_PROFILE {
        return i18nc!("@item:inlistbox letters any website accepts", "Universal");
    }
    entry.profile().name().unwrap_or(entry.id()).to_owned()
}

/// Why there is nothing to generate, or only something weaker.
fn message(analysis: &Analysis<'_>, site: &str) -> String {
    let conflicts = match &analysis.result {
        AnalysisResult::Ready(_) => return String::new(),
        AnalysisResult::Degraded { reasons, .. } => reasons,
        AnalysisResult::Impossible(conflicts) => conflicts,
        AnalysisResult::BudgetExceeded(BudgetLimit::Length) => {
            return i18n!("Choose a shorter length.");
        }
        AnalysisResult::BudgetExceeded(_) => {
            return i18n!("These options cannot be combined. Choose a shorter length.");
        }
    };
    // That a passphrase does not fit says less than why.
    let (mode, why): (Vec<_>, Vec<_>) = conflicts
        .iter()
        .partition(|conflict| matches!(conflict.kind, ConflictKind::ModeMismatch { .. }));
    why.into_iter()
        .chain(mode)
        .find_map(|conflict| explain(conflict, site))
        .unwrap_or_else(|| {
            if site.is_empty() {
                i18n!("Choose more character types.")
            } else {
                i18n!("%1 asks for other characters.", site)
            }
        })
}

/// `None` if the general explanation says it better.
fn explain(conflict: &Conflict, site: &str) -> Option<String> {
    if conflict.origin == ConflictOrigin::SitePolicy {
        return Some(i18n!("The known rules of %1 contradict each other.", site));
    }
    match &conflict.kind {
        ConflictKind::LengthRange {
            wanted_max,
            min: Some(min),
            ..
        } if wanted_max.is_some_and(|wanted| wanted < *min) => {
            Some(i18n!("%1 asks for at least %2 characters.", site, *min))
        }
        ConflictKind::LengthRange { max: Some(max), .. } => {
            Some(i18n!("%1 accepts at most %2 characters.", site, *max))
        }
        ConflictKind::QuotasExceedLength { needed, .. } => Some(i18np!(
            "At least one character is needed.",
            "At least %1 characters are needed.",
            *needed
        )),
        ConflictKind::ModeMismatch {
            kind: ProfileKind::Passphrase,
        } => Some(i18n!("%1 does not accept this passphrase.", site)),
        ConflictKind::ModeMismatch { .. } => Some(i18n!("%1 does not accept a PIN.", site)),
        _ => None,
    }
}
