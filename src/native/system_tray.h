#pragma once

class QObject;
class QWindow;

namespace kryptopass::desktop::native
{
// Installs the KDE StatusNotifierItem, bound to `receiver` for its actions.
// Without the system-tray build feature every function here is a no-op.
void install_system_tray(QObject *receiver);
void set_system_tray_enabled(bool enabled);
void set_system_tray_locked(bool vaultLocked);
void attach_system_tray_window(QWindow *window);

// KConfig-backed preferences. `show_tray_icon` gates the item; `close_to_tray`
// is read by QML to hide instead of quit, and only matters with the icon on.
bool show_tray_icon();
void set_show_tray_icon(bool enabled);
bool close_to_tray();
void set_close_to_tray(bool enabled);
}
