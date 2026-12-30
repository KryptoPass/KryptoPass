#pragma once
#include <QString>
namespace kryptopass::desktop::native
{
/// The file of an icon of the desktop's theme, or nothing if the theme lacks it.
QString theme_icon_file(const QString &name);
}
