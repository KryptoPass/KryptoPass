#pragma once
#include <KConfigGroup>
#include <KSharedConfig>

// Native preferences. They share <component name>rc (`org.kryptopass.desktoprc`)
// with the shortcuts that KActionCollection saves; every key lives here.
namespace kryptopass::desktop::native::settings
{
inline constexpr auto kGeneralGroup = "General";
// System tray: show the StatusNotifierItem and keep running when the window closes.
inline constexpr auto kShowTrayIcon = "ShowTrayIcon";
inline constexpr auto kCloseToTray = "CloseToTray";

inline constexpr auto kSecurityGroup = "Security";
inline constexpr auto kIdleLockSeconds = "IdleLockSeconds";
inline constexpr auto kClipboardAutoClearSeconds = "ClipboardAutoClearSeconds";
inline constexpr auto kKRunnerCopyConfirmation = "KRunnerCopyConfirmation";

inline constexpr auto kOpenPgpGroup = "OpenPGP";
// JSON owned by the Rust online-services model.
inline constexpr auto kOnlineServices = "OnlineServices";

inline KConfigGroup group(const char *name)
{
    return KSharedConfig::openConfig()->group(QLatin1String(name));
}
}
