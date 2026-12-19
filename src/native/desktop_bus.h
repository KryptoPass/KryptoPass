#pragma once

#include "rust/cxx.h"
#include <QObject>

namespace kryptopass::desktop::native
{

bool register_unique_application();
void install_activation_receiver(QObject *receiver);
void install_vault_bus_actions(QObject *receiver);
// Runs a kp-bus action (org.kryptopass.Vault) on the UI thread: queued to
// the receiver given to install_vault_bus_actions as receiveBusAction(action,
// argument). Safe to call from the bus thread.
void dispatch_bus_action(rust::Str action, rust::Str argument) noexcept;
// Copies an approved secret (Items.Copy) on the UI thread, with the sensitive
// clipboard's automatic clearing. Safe to call from the bus thread.
void queue_sensitive_copy(rust::Str text) noexcept;

}
