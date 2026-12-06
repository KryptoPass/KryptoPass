#pragma once

#include <QObject>

namespace kryptopass::desktop::native
{

// Public D-Bus surface of the vault: commands and lock state, never secrets or
// entry metadata. The system tray plasmoid is its only intended caller.
class VaultBusAdaptor final : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kryptopass.desktop.Vault")

public:
    using QObject::QObject;

    void set_locked(bool locked);

public Q_SLOTS:
    Q_SCRIPTABLE void Lock();
    Q_SCRIPTABLE void ShowWindow();
    Q_SCRIPTABLE void NewEntry();
    Q_SCRIPTABLE void Search();
    Q_SCRIPTABLE bool IsLocked() const;

Q_SIGNALS:
    void lockRequested();
    void showWindowRequested();
    void newEntryRequested();
    void searchRequested();
    void lockedChanged(bool locked);

private:
    bool locked_ = true;
};

bool register_unique_application();
void install_activation_receiver(QObject *receiver);
void install_vault_bus(QObject *receiver);
void install_vault_bus_actions(QObject *receiver);
void set_vault_bus_locked(bool locked);

}
