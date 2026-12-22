//! Preferences of the KRunner integration, stored as JSON in the application's
//! config directory so the desktop application and the runner share one file.
//!
//! The runner reloads it on every request: changing the plugin state, the
//! allowed programs or an action takes effect without restarting KRunner.

use std::fs::{self, OpenOptions};
use std::io::{self, Write};
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use serde::{Deserialize, Serialize};

/// Desktop application id, used for the private per-user config directory.
const APP_ID: &str = "org.kryptopass.desktop";
const CONFIG_FILE: &str = "krunner-v1.json";
const MAX_CONFIG_BYTES: u64 = 64 * 1024;
const MAX_CALLERS: usize = 64;
const MAX_CALLER_PATH_BYTES: usize = 4096;
const SETTINGS_VERSION: u32 = 1;

/// Bounds and choices exposed to the settings window.
pub const MIN_RESULTS: u32 = 1;
pub const MAX_RESULTS: u32 = 50;
pub const DEFAULT_MAX_RESULTS: u32 = 20;
/// KRunner `QueryMatch::CategoryRelevance` values.
pub const CATEGORY_RELEVANCES: [i32; 5] = [0, 30, 50, 70, 100];
pub const DEFAULT_CATEGORY_RELEVANCE: i32 = 100;

/// Executables allowed by default, separated by `:`. Packagers whose Plasma
/// lives elsewhere set `KP_KRUNNER_CALLERS` when building.
const CALLERS: &str = match option_env!("KP_KRUNNER_CALLERS") {
    Some(callers) => callers,
    None => "/usr/bin/krunner:/usr/bin/plasmashell",
};

static TEMP_SEQUENCE: AtomicU64 = AtomicU64::new(0);

/// Actions the runner may offer and execute.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct RunActions {
    pub copy_password: bool,
    pub copy_username: bool,
    pub copy_totp: bool,
}

impl Default for RunActions {
    fn default() -> Self {
        Self {
            copy_password: true,
            copy_username: true,
            copy_totp: true,
        }
    }
}

impl RunActions {
    /// Whether `field` (`password`, `username` or `totp`) may be copied.
    pub fn allows(&self, field: &str) -> bool {
        match field {
            "password" => self.copy_password,
            "username" => self.copy_username,
            "totp" => self.copy_totp,
            _ => false,
        }
    }
}

/// Persistent preferences of the KRunner plugin.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(default)]
pub struct KRunnerSettings {
    pub version: u32,
    pub enabled: bool,
    pub category_relevance: i32,
    pub max_results: u32,
    pub show_all_on_empty_query: bool,
    /// Folder names match too.
    pub search_folders: bool,
    /// Names of the item types match too.
    pub search_kinds: bool,
    pub show_details: bool,
    pub notify_on_copy: bool,
    pub actions: RunActions,
    pub allowed_callers: Vec<String>,
}

impl Default for KRunnerSettings {
    fn default() -> Self {
        Self {
            version: SETTINGS_VERSION,
            enabled: true,
            category_relevance: DEFAULT_CATEGORY_RELEVANCE,
            max_results: DEFAULT_MAX_RESULTS,
            show_all_on_empty_query: true,
            search_folders: false,
            search_kinds: false,
            show_details: true,
            notify_on_copy: true,
            actions: RunActions::default(),
            allowed_callers: default_callers(),
        }
    }
}

impl KRunnerSettings {
    /// Clamps values read from disk or changed by hand to the supported range.
    pub fn normalized(mut self) -> Self {
        self.version = SETTINGS_VERSION;
        self.category_relevance = nearest_category_relevance(self.category_relevance);
        self.max_results = self.max_results.clamp(MIN_RESULTS, MAX_RESULTS);
        self.allowed_callers = normalize_callers(self.allowed_callers);
        self
    }
}

/// Default allowed programs, from the build-time `KP_KRUNNER_CALLERS`.
pub fn default_callers() -> Vec<String> {
    normalize_callers(CALLERS.split(':').map(str::to_owned))
}

/// Keeps only non-empty, absolute, bounded paths, without duplicates.
pub fn normalize_callers(callers: impl IntoIterator<Item = String>) -> Vec<String> {
    let mut result: Vec<String> = Vec::new();
    for raw in callers {
        let trimmed = raw.trim();
        if trimmed.is_empty()
            || trimmed.len() > MAX_CALLER_PATH_BYTES
            || !Path::new(trimmed).is_absolute()
        {
            continue;
        }
        if result.iter().any(|known| known == trimmed) {
            continue;
        }
        result.push(trimmed.to_owned());
        if result.len() >= MAX_CALLERS {
            break;
        }
    }
    result
}

/// Resolves an existing program to the canonical path `/proc/<pid>/exe`
/// reports, so adding a symlink from a file dialog still matches the process.
pub fn canonical_program_path(raw: &str) -> Option<String> {
    let trimmed = raw.trim();
    if trimmed.is_empty()
        || trimmed.len() > MAX_CALLER_PATH_BYTES
        || !Path::new(trimmed).is_absolute()
    {
        return None;
    }
    let canonical = fs::canonicalize(trimmed).ok()?;
    if !canonical.is_file() {
        return None;
    }
    let text = canonical.to_str()?;
    (text.len() <= MAX_CALLER_PATH_BYTES).then(|| text.to_owned())
}

/// Closest KRunner category relevance supported by the settings window.
pub fn nearest_category_relevance(value: i32) -> i32 {
    CATEGORY_RELEVANCES
        .into_iter()
        .min_by_key(|candidate| (*candidate - value).abs())
        .unwrap_or(DEFAULT_CATEGORY_RELEVANCE)
}

/// `$XDG_CONFIG_HOME/org.kryptopass.desktop/krunner-v1.json`.
pub fn settings_path() -> Option<PathBuf> {
    let config_home = std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .filter(|path| path.is_absolute())
        .or_else(|| {
            std::env::var_os("HOME")
                .map(PathBuf::from)
                .filter(|path| path.is_absolute())
                .map(|home| home.join(".config"))
        })?;
    Some(config_home.join(APP_ID).join(CONFIG_FILE))
}

/// Reads the shared file; a missing or invalid file yields the defaults.
pub fn load() -> KRunnerSettings {
    let Some(path) = settings_path() else {
        return KRunnerSettings::default();
    };
    let Ok(metadata) = fs::symlink_metadata(&path) else {
        return KRunnerSettings::default();
    };
    if metadata.file_type().is_symlink() || !metadata.is_file() || metadata.len() > MAX_CONFIG_BYTES
    {
        return KRunnerSettings::default();
    }
    let Ok(text) = fs::read_to_string(&path) else {
        return KRunnerSettings::default();
    };
    serde_json::from_str::<KRunnerSettings>(&text)
        .unwrap_or_default()
        .normalized()
}

impl KRunnerSettings {
    /// Atomically writes the settings with owner-only permissions.
    pub fn save(&self) -> io::Result<()> {
        let normalized = self.clone().normalized();
        let path = settings_path()
            .ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, "no config directory"))?;
        let directory = path
            .parent()
            .ok_or_else(|| io::Error::new(io::ErrorKind::NotFound, "no config directory"))?;
        fs::create_dir_all(directory)?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            fs::set_permissions(directory, fs::Permissions::from_mode(0o700))?;
        }
        let contents = serde_json::to_vec_pretty(&normalized).map_err(io::Error::other)?;
        let temporary = directory.join(format!(
            ".krunner-v1-{}-{}.tmp",
            std::process::id(),
            TEMP_SEQUENCE.fetch_add(1, Ordering::Relaxed)
        ));
        let result =
            write_temporary(&temporary, &contents).and_then(|()| fs::rename(&temporary, &path));
        if result.is_err() {
            let _ = fs::remove_file(&temporary);
        }
        result
    }
}

fn write_temporary(path: &Path, contents: &[u8]) -> io::Result<()> {
    let mut options = OpenOptions::new();
    options.write(true).create_new(true);
    #[cfg(unix)]
    {
        use std::os::unix::fs::OpenOptionsExt;
        options.mode(0o600);
    }
    let mut file = options.open(path)?;
    file.write_all(contents)?;
    file.sync_all()
}
