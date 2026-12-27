//! The password generator dialog. The rules, the profiles and the catalog of
//! websites are in `kp-generator` and `kp-generator-catalog`; here they are
//! only put into words.

use std::num::NonZeroU32;
use std::pin::Pin;

use cxx_qt::{CxxQtType, Threading};
use cxx_qt_lib::QString;
use kryptopass_generator::rand_core::OsRng;
use kryptopass_generator::{
    AnalysisResult, BudgetLimit, CharacterClass, Conflict, ConflictKind, ConflictOrigin, Plan,
    PlanSize, ProfileKind, generate,
};
use kryptopass_generator_catalog::{Analysis, ProfileEntry, Profiles, Request, Sites};
use kryptopass_i18n::{i18n, i18nc, i18np};
use serde::Deserialize;

use super::native_ffi::ffi as native_ffi;

/// The profile until the user chooses another.
const DEFAULT_PROFILE: &str = "password";

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
    }

    #[auto_cxx_name]
    extern "RustQt" {
        /// Generates passwords, passphrases and PINs. It needs no vault.
        #[qobject]
        #[qml_element]
        /// `[{id, label, kind}]`, the user's language first; `[]` until `prepare`.
        #[qproperty(QString, profiles_json, cxx_name = "profilesJson", READ, NOTIFY)]
        /// Id of the profile used last.
        #[qproperty(QString, profile, READ, NOTIFY)]
        /// `{usable, reduced, size, bits, site, message}` of the last `analyze`.
        #[qproperty(QString, analysis_json, cxx_name = "analysisJson", READ, NOTIFY)]
        /// `analysisJson` is still for an earlier request.
        #[qproperty(bool, busy, READ, NOTIFY)]
        type GeneratorController = super::GeneratorControllerRust;

        /// Reads the profiles, the first time.
        #[qinvokable]
        fn prepare(self: Pin<&mut Self>);

        /// Finds out what `{profile, size, without, excluded, addresses,
        /// followSite}` gives.
        #[qinvokable]
        fn analyze(self: Pin<&mut Self>, request_json: &QString);

        /// A new value for the last analysis; empty if there is none.
        #[qinvokable]
        fn generate(self: Pin<&mut Self>) -> QString;
    }

    impl cxx_qt::Threading for GeneratorController {}
}

#[derive(Default)]
pub struct GeneratorControllerRust {
    profiles_json: QString,
    profile: QString,
    analysis_json: QString,
    busy: bool,
    /// What the last analysis allows, and its profile.
    plan: Option<(Plan, String)>,
    revision: u64,
}

/// What the dialog has on screen.
#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Choices {
    profile: String,
    /// 0 for the one of the profile.
    size: u32,
    without: Vec<String>,
    excluded: String,
    /// Those of the item.
    addresses: Vec<String>,
    follow_site: bool,
}

impl qobject::GeneratorController {
    pub fn prepare(mut self: Pin<&mut Self>) {
        if self.profiles_json().is_empty() {
            let profiles = profiles_json(&crate::vault_access::language());
            self.as_mut().rust_mut().profiles_json = QString::from(profiles);
            self.as_mut().profiles_json_changed();
        }
        let saved = native_ffi::generator_profile();
        let known = Profiles::built_in().get(&String::from(&saved)).is_some();
        let profile = if known {
            saved
        } else {
            QString::from(DEFAULT_PROFILE)
        };
        if self.profile() != &profile {
            self.as_mut().rust_mut().profile = profile;
            self.as_mut().profile_changed();
        }
    }

    pub fn analyze(mut self: Pin<&mut Self>, request_json: &QString) {
        let choices: Choices = match serde_json::from_str(&String::from(request_json)) {
            Ok(choices) => choices,
            Err(error) => {
                tracing::warn!(phase = "generator", stage = "request", %error, "generator request not understood");
                return;
            }
        };
        let revision = self.revision.wrapping_add(1);
        {
            let mut state = self.as_mut().rust_mut();
            state.revision = revision;
            state.plan = None;
        }
        self.as_mut().set_busy(true);
        crate::qt::jobs::run_blocking(
            self.qt_thread(),
            move || choices.analyze(),
            move |mut controller, (json, plan)| {
                if controller.revision != revision {
                    return;
                }
                {
                    let mut state = controller.as_mut().rust_mut();
                    state.analysis_json = QString::from(json);
                    state.plan = plan;
                }
                controller.as_mut().analysis_json_changed();
                controller.set_busy(false);
            },
        );
    }

    pub fn generate(self: Pin<&mut Self>) -> QString {
        let Some((plan, profile)) = &self.plan else {
            return QString::default();
        };
        match generate(plan, &mut OsRng) {
            Ok(secret) => {
                let profile = QString::from(profile);
                if native_ffi::generator_profile() != profile {
                    native_ffi::set_generator_profile(&profile);
                }
                QString::from(secret.as_str())
            }
            Err(error) => {
                tracing::warn!(phase = "generator", stage = "generate", %error, "nothing generated");
                QString::default()
            }
        }
    }

    fn set_busy(mut self: Pin<&mut Self>, busy: bool) {
        if *self.busy() != busy {
            self.as_mut().rust_mut().busy = busy;
            self.as_mut().busy_changed();
        }
    }
}

impl Choices {
    fn analyze(self) -> (String, Option<(Plan, String)>) {
        let sites = Sites::built_in();
        let address = self
            .addresses
            .into_iter()
            .find(|address| sites.find_address(address).is_some());
        // Also when its rules are not followed, to be able to follow them.
        let site = address
            .as_deref()
            .and_then(|address| sites.find_address(address))
            .map(|site| site.domain);
        let request = Request {
            profile: self.profile,
            size: NonZeroU32::new(self.size),
            without: self
                .without
                .iter()
                .filter_map(|class| class_named(class))
                .collect(),
            excluded: self.excluded,
            address: address.filter(|_| self.follow_site),
        };
        let Ok(analysis) = request.analyze(Profiles::built_in(), sites) else {
            tracing::warn!(phase = "generator", profile = %request.profile, "unknown generator profile");
            return ("{}".into(), None);
        };
        let message = message(&analysis);
        let reduced = matches!(analysis.result, AnalysisResult::Degraded { .. });
        let plan = match analysis.result {
            AnalysisResult::Ready(plan) => Some(plan),
            // The dialog says why it is weaker before offering it.
            AnalysisResult::Degraded { alternative, .. } => Some(alternative),
            AnalysisResult::Impossible(_) | AnalysisResult::BudgetExceeded(_) => None,
        };
        let size = plan.as_ref().map_or(0, |plan| match plan.size() {
            PlanSize::Characters(size) | PlanSize::Words(size) => size,
        });
        let json = serde_json::json!({
            "usable": plan.is_some(),
            "reduced": reduced,
            "size": size,
            "bits": plan.as_ref().map_or(0.0, |plan| plan.entropy_bits().floor()),
            "site": site.unwrap_or_default(),
            "message": message,
        });
        (json.to_string(), plan.map(|plan| (plan, request.profile)))
    }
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
    let profile = entry.profile();
    let name = profile.name().unwrap_or(entry.id());
    match (profile.kind(), entry.language()) {
        (ProfileKind::Password, None) if entry.id() == DEFAULT_PROFILE => {
            i18nc!(
                "@item:inlistbox password accepted by any website",
                "Universal"
            )
        }
        (ProfileKind::Passphrase, _) => i18nc!(
            "@item:inlistbox %1 is the name of a language",
            "Passphrase (%1)",
            name
        ),
        _ => name.to_owned(),
    }
}

/// Why there is nothing to generate, or only something weaker.
fn message(analysis: &Analysis<'_>) -> String {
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
    let site = analysis.site.unwrap_or_default();
    conflicts
        .iter()
        .find_map(|conflict| explain(conflict, site))
        .unwrap_or_else(|| {
            if site.is_empty() {
                i18n!("Choose more character types or exclude fewer.")
            } else {
                i18n!("%1 does not accept some of these characters.", site)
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
