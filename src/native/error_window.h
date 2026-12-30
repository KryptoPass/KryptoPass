#pragma once

#include <QString>

namespace kryptopass::desktop::native
{
/// Returns when the person closes it. It is made of widgets, so it does not need QML.
void show_error_window(const QString &title, const QString &text, const QString &details);
}
