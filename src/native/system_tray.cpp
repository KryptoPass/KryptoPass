#include "native/system_tray.h"
#include "native/settings.h"

#include <QMetaObject>

#ifdef KRYPTOPASS_SYSTEM_TRAY
#include <KAboutData>
#include <KLocalizedString>
#include <KStatusNotifierItem>

#include <QAction>
#include <QApplication>
#include <QIcon>
#include <QMenu>
#include <QString>
#include <QWindow>
#endif

namespace
{
#ifdef KRYPTOPASS_SYSTEM_TRAY
// The item lives for the whole application; installing it twice is a mistake.
class SystemTray
{
public:
    explicit SystemTray(QObject *receiver)
        : receiver_(receiver)
        , item_(new KStatusNotifierItem(qApp))
    {
        item_->setCategory(KStatusNotifierItem::ApplicationStatus);
        // The menu below is the whole surface; KDE's automatic Quit item is not needed.
        item_->setStandardActionsEnabled(false);
        buildMenu();
        updateState();
        setEnabled(kryptopass::desktop::native::show_tray_icon());
    }

    void setEnabled(bool enabled)
    {
        if (enabled_ == enabled)
            return;
        enabled_ = enabled;
        item_->setStatus(enabled ? KStatusNotifierItem::Active : KStatusNotifierItem::Passive);
    }

    void setVaultLocked(bool vaultLocked)
    {
        if (locked_ == vaultLocked)
            return;
        locked_ = vaultLocked;
        updateState();
    }

    void setAssociatedWindow(QWindow *window)
    {
        // KStatusNotifierItem toggles this window on activation and keeps the token.
        item_->setAssociatedWindow(window);
    }

private:
    void buildMenu()
    {
        const QString appName = KAboutData::applicationData().displayName();
        auto *menu = new QMenu;

        auto *showAction = menu->addAction(QIcon::fromTheme(QStringLiteral("window-new")), i18nc("@action", "Show %1", appName));
        QObject::connect(showAction, &QAction::triggered, item_, [this] {
            dispatch(QStringLiteral("show"));
        });

        menu->addSeparator();
        newEntryAction_ = menu->addAction(QIcon::fromTheme(QStringLiteral("document-new")), i18nc("@action", "New Item…"));
        QObject::connect(newEntryAction_, &QAction::triggered, item_, [this] {
            dispatch(QStringLiteral("newEntry"));
        });
        searchAction_ = menu->addAction(QIcon::fromTheme(QStringLiteral("edit-find")), i18nc("@action", "Search the Vault…"));
        QObject::connect(searchAction_, &QAction::triggered, item_, [this] {
            dispatch(QStringLiteral("find"));
        });

        menu->addSeparator();
        lockAction_ = menu->addAction(i18nc("@action", "Lock Vault"));
        QObject::connect(lockAction_, &QAction::triggered, item_, [this] {
            dispatch(QStringLiteral("lockVault"));
        });

        menu->addSeparator();
        auto *configureAction = menu->addAction(QIcon::fromTheme(QStringLiteral("preferences-other")), i18nc("@action", "Configure %1…", appName));
        QObject::connect(configureAction, &QAction::triggered, item_, [this] {
            dispatch(QStringLiteral("configureApp"));
        });
        auto *quitAction = menu->addAction(QIcon::fromTheme(QStringLiteral("application-exit")), i18nc("@action", "Quit %1", appName));
        QObject::connect(quitAction, &QAction::triggered, item_, [this] {
            dispatch(QStringLiteral("quit"));
        });

        item_->setContextMenu(menu);
    }

    void updateState()
    {
        const auto about = KAboutData::applicationData();
        const QString appName = about.displayName();
        const QString iconName = about.desktopFileName().isEmpty() ? about.componentName() : about.desktopFileName();

        item_->setTitle(appName);
        item_->setIconByName(iconName);
        item_->setOverlayIconByName(locked_ ? QStringLiteral("object-locked") : QString());
        item_->setToolTip(iconName, appName, locked_ ? i18nc("@info:status", "Vault locked") : i18nc("@info:status", "Vault unlocked"));

        // Nothing about the vault may be triggered from the tray while it is locked.
        if (newEntryAction_)
            newEntryAction_->setEnabled(!locked_);
        if (searchAction_)
            searchAction_->setEnabled(!locked_);
        if (lockAction_) {
            lockAction_->setText(locked_ ? i18nc("@action", "Unlock Vault") : i18nc("@action", "Lock Vault"));
            lockAction_->setIcon(QIcon::fromTheme(locked_ ? QStringLiteral("object-unlocked") : QStringLiteral("object-locked")));
        }
    }

    void dispatch(const QString &action)
    {
        if (!receiver_)
            return;
        QMetaObject::invokeMethod(receiver_, "receiveTrayAction", Qt::QueuedConnection, Q_ARG(QString, action));
    }

    QObject *receiver_ = nullptr;
    KStatusNotifierItem *item_ = nullptr;
    QAction *newEntryAction_ = nullptr;
    QAction *searchAction_ = nullptr;
    QAction *lockAction_ = nullptr;
    bool locked_ = false;
    bool enabled_ = false;
};

SystemTray *tray = nullptr;
#endif
}

namespace kryptopass::desktop::native
{
#ifdef KRYPTOPASS_SYSTEM_TRAY
void install_system_tray(QObject *receiver)
{
    if (tray || !receiver)
        return;
    tray = new SystemTray(receiver);
}

void set_system_tray_enabled(bool enabled)
{
    if (tray)
        tray->setEnabled(enabled);
}

void set_system_tray_locked(bool vaultLocked)
{
    if (tray)
        tray->setVaultLocked(vaultLocked);
}

void attach_system_tray_window(QWindow *window)
{
    if (tray)
        tray->setAssociatedWindow(window);
}
#else
void install_system_tray(QObject *receiver)
{
    Q_UNUSED(receiver);
}

void set_system_tray_enabled(bool enabled)
{
    Q_UNUSED(enabled);
}

void set_system_tray_locked(bool vaultLocked)
{
    Q_UNUSED(vaultLocked);
}

void attach_system_tray_window(QWindow *window)
{
    Q_UNUSED(window);
}
#endif

bool show_tray_icon()
{
    return settings::group(settings::kGeneralGroup).readEntry(settings::kShowTrayIcon, true);
}

void set_show_tray_icon(bool enabled)
{
    auto group = settings::group(settings::kGeneralGroup);
    group.writeEntry(settings::kShowTrayIcon, enabled);
    settings::save(group);
    set_system_tray_enabled(enabled);
}

bool close_to_tray()
{
    return settings::group(settings::kGeneralGroup).readEntry(settings::kCloseToTray, true);
}

void set_close_to_tray(bool enabled)
{
    auto group = settings::group(settings::kGeneralGroup);
    group.writeEntry(settings::kCloseToTray, enabled);
    settings::save(group);
}
}
