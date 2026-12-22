#pragma once

#include <QString>

namespace kryptopass::desktop::native
{
// How often KRunner asks before copying a secret: "automatic", "session" or
// "entry". It lives with the app's own settings, not in the file that the
// runner reads. An unknown value means "entry", the strictest.
QString krunner_copy_confirmation();
void set_krunner_copy_confirmation(const QString &value);
}
