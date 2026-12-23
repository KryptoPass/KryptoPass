#include "native/krunner_settings.h"

#include "native/settings.h"

namespace kryptopass::desktop::native
{
QString krunner_copy_confirmation()
{
    const QString value = settings::group(settings::kSecurityGroup).readEntry(settings::kKRunnerCopyConfirmation, QStringLiteral("session"));
    if (value == QLatin1String("automatic") || value == QLatin1String("session")) {
        return value;
    }
    return QStringLiteral("entry");
}

void set_krunner_copy_confirmation(const QString &value)
{
    auto group = settings::group(settings::kSecurityGroup);
    group.writeEntry(settings::kKRunnerCopyConfirmation, value);
    settings::save(group);
}
}
