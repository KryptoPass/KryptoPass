#include "native/item_list_settings.h"

#include "native/settings.h"

namespace kryptopass::desktop::native
{
QString item_list_order()
{
    return settings::group(settings::kItemListGroup).readEntry(settings::kItemListOrder, QString());
}

void set_item_list_order(const QString &order)
{
    auto group = settings::group(settings::kItemListGroup);
    group.writeEntry(settings::kItemListOrder, order);
    settings::save(group);
}
}
