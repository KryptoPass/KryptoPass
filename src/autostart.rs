//! «Start with the session»: an XDG autostart entry that launches this binary
//! with `--background`, so the vault stays locked and no window opens until
//! the user asks for one. Linux only for now; other platforms report it as
//! unsupported until they get their own mechanism.

use std::path::{Path, PathBuf};

/// The flag the autostart entry passes; parsed in `native/command_line.cpp`.
pub const BACKGROUND_FLAG: &str = "--background";

/// `$XDG_CONFIG_HOME/autostart/<app id>.desktop`, or `~/.config/autostart/…`.
fn entry_path() -> Option<PathBuf> {
    let config = std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .filter(|path| path.is_absolute())
        .or_else(|| std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".config")))?;
    Some(
        config
            .join("autostart")
            .join(format!("{}.desktop", crate::app_info::APP.desktop_file_id)),
    )
}

/// Whether the platform has an autostart mechanism this build can manage.
pub fn supported() -> bool {
    cfg!(target_os = "linux") && entry_path().is_some()
}

/// True when our entry exists and the user did not disable it (`Hidden=true`,
/// as KDE's Autostart settings write it).
pub fn enabled() -> bool {
    let Some(path) = entry_path() else {
        return false;
    };
    match std::fs::read_to_string(&path) {
        Ok(text) => !text
            .lines()
            .any(|line| line.trim().eq_ignore_ascii_case("Hidden=true")),
        Err(_) => false,
    }
}

/// Writes or removes the entry. Errors are logged and returned; nothing
/// about the vault depends on it.
pub fn set_enabled(enabled: bool) -> std::io::Result<()> {
    let Some(path) = entry_path() else {
        tracing::warn!(
            phase = "autostart",
            reason = "no_config_dir",
            "autostart unavailable"
        );
        return Err(std::io::Error::other("no config directory"));
    };
    let result = if enabled {
        write_entry(&path)
    } else {
        match std::fs::remove_file(&path) {
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(()),
            other => other,
        }
    };
    match &result {
        Ok(()) => {
            tracing::info!(phase = "autostart", enabled, path = %path.display(), "autostart updated")
        }
        Err(error) => tracing::warn!(phase = "autostart", enabled, %error, "autostart not updated"),
    }
    result
}

fn write_entry(path: &Path) -> std::io::Result<()> {
    let executable = std::env::current_exe()?;
    let executable = executable.to_string_lossy();
    // Desktop Entry Exec quoting: wrap in double quotes and escape the four
    // reserved characters, so a path with spaces still runs this binary.
    let quoted: String = executable
        .chars()
        .flat_map(|c| match c {
            '"' | '`' | '$' | '\\' => vec!['\\', c],
            c => vec![c],
        })
        .collect();
    let app = &crate::app_info::APP;
    let entry = format!(
        "[Desktop Entry]\n\
         Type=Application\n\
         Name={name}\n\
         Comment={comment}\n\
         Icon={icon}\n\
         Exec=\"{quoted}\" {flag}\n\
         Terminal=false\n\
         NoDisplay=true\n\
         X-KDE-autostart-phase=2\n\
         X-GNOME-Autostart-enabled=true\n",
        name = app.display_name,
        comment = app.description,
        icon = app.desktop_file_id,
        flag = BACKGROUND_FLAG,
    );
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    let temporary = path.with_extension("desktop.tmp");
    std::fs::write(&temporary, entry)?;
    std::fs::rename(&temporary, path)
}
