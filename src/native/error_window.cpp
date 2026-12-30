#include "error_window.h"

#include <KMessageBox>

namespace kryptopass::desktop::native
{
void show_error_window(const QString &title, const QString &text, const QString &details)
{
    KMessageBox::detailedError(nullptr, text, details, title);
}
}
