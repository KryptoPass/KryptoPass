#include "native/generator_settings.h"

#include "native/settings.h"

namespace kryptopass::desktop::native
{
QString generator_kind()
{
    return settings::group(settings::kGeneratorGroup).readEntry(settings::kGeneratorKind, QString());
}

QString generator_profile(const QString &kind)
{
    return settings::group(settings::kGeneratorGroup).readEntry(kind, QString());
}

void set_generator_profile(const QString &kind, const QString &id)
{
    auto group = settings::group(settings::kGeneratorGroup);
    group.writeEntry(settings::kGeneratorKind, kind);
    group.writeEntry(kind, id);
    settings::save(group);
}
}
