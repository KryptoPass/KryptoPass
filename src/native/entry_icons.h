#pragma once
#include "rust/cxx.h"
#include <QQmlEngine>
#include <QString>
#include <QStringList>
namespace kryptopass::desktop::native
{
rust::Vec<std::uint8_t> normalize_entry_icon(rust::Slice<const std::uint8_t> bytes);
bool valid_entry_icon(rust::Slice<const std::uint8_t> bytes);
void install_entry_icon_provider(QQmlEngine &engine);
void prefetch_favicons(const QStringList &hosts);
rust::Vec<std::uint8_t> entry_icon_bytes(rust::Str source) noexcept;
rust::Vec<std::uint8_t> rasterize_entry_icon(rust::Slice<const std::uint8_t> bytes);
// The sealed icon cache, in Rust (icon_cache.rs).
rust::Vec<std::uint8_t> read_site_icon(rust::Str host) noexcept;
void store_site_icon(rust::Str host, rust::Slice<const std::uint8_t> png) noexcept;
QString cache_directory();
}
