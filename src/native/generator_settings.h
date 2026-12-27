#pragma once

#include <QString>

namespace kryptopass::desktop::native
{
// What was generated last: `password`, `passphrase` or `pin`; empty if nothing yet.
QString generator_kind();
// Id of the profile used last for a kind; empty if there is none yet.
QString generator_profile(const QString &kind);
void set_generator_profile(const QString &kind, const QString &id);
}
