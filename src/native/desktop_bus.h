#pragma once

#include "rust/cxx.h"
#include <QDBusContext>
#include <QObject>
#include <QString>

namespace kryptopass::desktop::native
{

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
void install_runner_bus(QObject *receiver);
void install_vault_bus_actions(QObject *receiver);
// Runs a kp-bus action (org.kryptopass.Vault) on the UI thread: queued to
// the receiver given to install_vault_bus_actions as receiveBusAction(action,
// argument). Safe to call from the bus thread.
void dispatch_bus_action(rust::Str action, rust::Str argument) noexcept;

}
