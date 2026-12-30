#include "native/item_list_settings.h"

#include "native/settings.h"

namespace kryptopass::desktop::native
{
QString item_list_order()
{
    return settings::group(settings::kItemListGroup).readEntry(settings::kItemListOrder, QString());
}

bool item_list_descending()
{
    return settings::group(settings::kItemListGroup).readEntry(settings::kItemListDescending, item_list_order() != QLatin1String("title"));
}

void set_item_list_order(const QString &order, bool descending)
{
    auto group = settings::group(settings::kItemListGroup);
    group.writeEntry(settings::kItemListOrder, order);
    group.writeEntry(settings::kItemListDescending, descending);
    settings::save(group);
}

bool item_list_favorites_first()
{
    return settings::group(settings::kItemListGroup).readEntry(settings::kItemListFavoritesFirst, false);
}

void set_item_list_favorites_first(bool first)
{
    auto group = settings::group(settings::kItemListGroup);
    group.writeEntry(settings::kItemListFavoritesFirst, first);
    settings::save(group);
}
}
