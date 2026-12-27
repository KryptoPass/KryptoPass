#include "native/generator_settings.h"

#include "native/settings.h"

namespace kryptopass::desktop::native
{
QString generator_profile()
{
    return settings::group(settings::kGeneralGroup).readEntry(settings::kGeneratorProfile, QString());
}

void set_generator_profile(const QString &id)
{
    auto group = settings::group(settings::kGeneralGroup);
    group.writeEntry(settings::kGeneratorProfile, id);
    settings::save(group);
}
}
