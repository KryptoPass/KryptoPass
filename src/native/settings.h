#pragma once
#include <KConfigGroup>
#include <KSharedConfig>
#include <kconfig_version.h>

// Native preferences. They share <component name>rc (`org.kryptopass.desktoprc`)
// with the shortcuts that KActionCollection saves; every key lives here.
namespace kryptopass::desktop::native::settings
{
inline constexpr auto kGeneralGroup = "General";
// System tray: show the StatusNotifierItem and keep running when the window closes.
inline constexpr auto kShowTrayIcon = "ShowTrayIcon";
inline constexpr auto kCloseToTray = "CloseToTray";

// Order of the item list: `title`, `modified` or `added`.
inline constexpr auto kItemListGroup = "ItemList";
inline constexpr auto kItemListOrder = "Order";
inline constexpr auto kItemListDescending = "Descending";
inline constexpr auto kItemListFavoritesFirst = "FavoritesFirst";

inline constexpr auto kSecurityGroup = "Security";
inline constexpr auto kIdleLockSeconds = "IdleLockSeconds";
inline constexpr auto kClipboardAutoClearSeconds = "ClipboardAutoClearSeconds";
inline constexpr auto kKRunnerCopyConfirmation = "KRunnerCopyConfirmation";

// The kind generated last, and the profile used last for each kind, by its name.
inline constexpr auto kGeneratorGroup = "Generator";
inline constexpr auto kGeneratorKind = "Kind";

inline constexpr auto kOpenPgpGroup = "OpenPGP";
// JSON owned by the Rust online-services model.
inline constexpr auto kOnlineServices = "OnlineServices";

inline KConfigGroup group(const char *name)
{
    return KSharedConfig::openConfig()->group(QLatin1String(name));
}

// Writes the group to disk before returning; false if it could not.
inline bool save(KConfigGroup &group)
{
#if KCONFIG_VERSION >= QT_VERSION_CHECK(6, 33, 0)
    return group.syncNow();
#else
    return group.sync();
#endif
}
}
