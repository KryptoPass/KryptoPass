#pragma once
#include <QQmlEngine>
namespace kryptopass::desktop::native
{
/// Keeps QML off the network. Names of keys, folders and websites come from other people, and
/// a control that reads markup in one would load its remote images. Website icons do not go
/// through here: they have their own service.
void block_qml_network(QQmlEngine &engine);
}
