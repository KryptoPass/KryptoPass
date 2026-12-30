#pragma once

#include <QString>

namespace kryptopass::desktop::native
{
// Order chosen for the item list; empty if none was chosen yet.
QString item_list_order();
void set_item_list_order(const QString &order);
}
