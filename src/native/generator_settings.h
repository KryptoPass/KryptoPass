#pragma once

#include <QString>

namespace kryptopass::desktop::native
{
// Id of the generator profile used last; empty if there is none yet.
QString generator_profile();
void set_generator_profile(const QString &id);
}
