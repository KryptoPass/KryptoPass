//! Non-secret candidates and on-demand clipboard copies for the KRunner runner.
//!
//! The runner lives in another process and talks to the app over D-Bus. It only
//! receives item identifiers and titles; a copy is performed here, in the app,
//! with the existing sensitive clipboard. Nothing is read while the vault is
//! locked.
//!
//! Any process of the session can call `/Runner`, so the native adaptor asks
//! [`runner_caller_allowed`] first: only the `kryptopass-krunner` installed next
//! to this binary may list titles or ask for a copy.

use std::path::PathBuf;
use std::time::{SystemTime, UNIX_EPOCH};

use kryptopass_process::{Procfs, identify, is_still, runs_one_of};

use serde::Serialize;

#[derive(Serialize)]
struct CandidateJson {
    id: String,
    title: String,
    revision: u64,
}

/// The runner this app accepts: `kryptopass-krunner` in this binary's directory.
/// Both are installed to the same `bin` directory, and a build keeps them in
/// the same target directory.
fn expected_runner() -> Option<PathBuf> {
    let own = identify(&Procfs, std::process::id())?;
    Some(own.exe.parent()?.join("kryptopass-krunner"))
}

/// Whether `pid` runs the expected runner as this user. The adaptor asks the
/// bus for the PID again afterwards, so the process cannot have been replaced.
pub(crate) fn runner_caller_allowed(pid: u32) -> bool {
    let source = Procfs;
    let (Some(expected), Some(caller)) = (expected_runner(), identify(&source, pid)) else {
        tracing::warn!(pid, "Runner: refused a caller that could not be identified");
        return false;
    };
    let allowed =
        runs_one_of(&source, &caller, &[expected.as_path()]) && is_still(&source, &caller);
    if !allowed {
        tracing::warn!(pid, exe = %caller.exe.display(), "Runner: refused a call from an unexpected process");
    }
    allowed
}

/// JSON array of fillable logins, or `[]` when the vault is locked or unavailable.
pub(crate) fn runner_candidates_json() -> Vec<u8> {
    if !kryptopass_backend::search::is_unlocked() {
        return b"[]".to_vec();
    }
    let Ok(vault) = kryptopass_backend::vault_access::open_background() else {
        return b"[]".to_vec();
    };
    let Ok(candidates) = kryptopass_app::candidates(&vault) else {
        return b"[]".to_vec();
    };
    let candidates: Vec<CandidateJson> = candidates
        .into_iter()
        .map(|candidate| CandidateJson {
            id: candidate.id.0.to_string(),
            title: candidate.title,
            revision: candidate.revision,
        })
        .collect();
    serde_json::to_vec(&candidates).unwrap_or_else(|_| b"[]".to_vec())
}

/// Copies one field of an item to the sensitive clipboard. Never returns the value.
pub(crate) fn runner_copy(id: &str, field: &str) -> bool {
    if !kryptopass_backend::search::is_unlocked() {
        return false;
    }
    let Ok(vault) = kryptopass_backend::vault_access::open_background() else {
        return false;
    };
    let Ok(candidates) = kryptopass_app::candidates(&vault) else {
        return false;
    };
    let Some(candidate) = candidates
        .into_iter()
        .find(|candidate| candidate.id.0.to_string() == id)
    else {
        return false;
    };
    let Ok(credentials) = kryptopass_app::credentials(&vault, &candidate) else {
        return false;
    };
    let value = match field {
        "password" => credentials.password,
        "username" => credentials.username,
        "totp" => credentials.totp.and_then(|uri| totp_code(uri.as_str())),
        _ => {
            tracing::warn!("Runner: refused a copy of an unknown field");
            return false;
        }
    };
    let Some(value) = value else {
        return false;
    };
    let text = cxx_qt_lib::QString::from(value.as_str());
    unsafe {
        crate::ui_adapters::native_ffi::ffi::copy_sensitive(
            &text,
            crate::ui_adapters::native_ffi::ffi::auto_clear_seconds(),
        )
    }
}

fn totp_code(uri: &str) -> Option<kryptopass_secure_memory::SensitiveText> {
    let config = kryptopass_core::parse_totp_input(uri).ok().flatten()?;
    let seconds = SystemTime::now().duration_since(UNIX_EPOCH).ok()?.as_secs();
    let mut snapshot = kryptopass_core::generate_totp(&config, seconds).ok()?;
    Some(std::mem::take(&mut snapshot.current))
}
