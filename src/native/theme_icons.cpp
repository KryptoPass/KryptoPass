#include "native/theme_icons.h"

#include <KIconLoader>

namespace kryptopass::desktop::native
{
QString theme_icon_file(const QString &name)
{
    // At this size Breeze draws them with one color, the one of the text.
    constexpr int kSize = 22;
    return KIconLoader::global()->iconPath(name, -kSize, true);
}
}
