#pragma once

#include <QString>

namespace kryptopass::desktop::native
{
// Order chosen for the item list; empty if none was chosen yet.
QString item_list_order();
// Z to A, or the newest first; if not chosen yet, only names start ascending.
bool item_list_descending();
void set_item_list_order(const QString &order, bool descending);

bool item_list_favorites_first();
void set_item_list_favorites_first(bool first);
}
