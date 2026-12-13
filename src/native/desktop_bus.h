#pragma once

#include "rust/cxx.h"
#include <QDBusContext>
#include <QObject>
#include <QString>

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
    // Opens the app's own settings window (the Plasma widget's «Configure…»).
    Q_SCRIPTABLE void Configure();
    // Shows the window with the devices list.
    Q_SCRIPTABLE void ShowDevices();

Q_SIGNALS:
    void lockRequested();
    void showWindowRequested();
    void newEntryRequested();
    void searchRequested();
    void configureRequested();
    void showDevicesRequested();
    void lockedChanged(bool locked);

private:
    bool locked_ = true;
};

// Non-secret surface for the KRunner runner: fillable login titles, and a copy
// action that writes to the sensitive clipboard without returning the value.
// Any process of the session can call it, so every call checks that the sender
// is the installed kryptopass-krunner. Declared unconditionally so moc always
// emits its metaobject; the interface is only registered when the feature is
// enabled.
class RunnerBusAdaptor final : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.kryptopass.desktop.Runner")

public:
    using QObject::QObject;

public Q_SLOTS:
    Q_SCRIPTABLE QString Candidates() const;
    Q_SCRIPTABLE bool Copy(const QString &id, const QString &field);

private:
    bool callerAllowed() const;
};

rust::Vec<std::uint8_t> runner_candidates_json() noexcept;
bool runner_copy(rust::Str id, rust::Str field) noexcept;
bool runner_caller_allowed(std::uint32_t pid) noexcept;

bool register_unique_application();
void install_activation_receiver(QObject *receiver);
void install_vault_bus(QObject *receiver);
void install_runner_bus(QObject *receiver);
void install_vault_bus_actions(QObject *receiver);
void set_vault_bus_locked(bool locked);

}
