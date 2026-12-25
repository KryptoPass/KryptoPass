//! The icons of the vault's sites, kept on disk sealed with a key that only
//! exists while the vault is open.

use std::path::Path;
use std::sync::OnceLock;

use kryptopass_icon_cache::{IconCache, remove_readable_cache};

static CACHE: OnceLock<IconCache> = OnceLock::new();

/// Uses `cache`, the application's cache directory, and clears what earlier
/// versions left readable in it. Only the first call counts.
pub(crate) fn install(cache: &str) {
    if cache.is_empty() {
        tracing::warn!("no cache directory: site icons are downloaded each time");
        return;
    }
    let cache = Path::new(cache);
    remove_readable_cache(&cache.join("favicons"));
    let _ = CACHE.set(IconCache::new(cache.join("site-icons")));
}

/// The stored PNG of `host`, or nothing. Never touches the network.
pub(crate) fn read_site_icon(host: &str) -> Vec<u8> {
    let icon = CACHE.get().and_then(|cache| {
        let key = crate::vault_access::icon_cache_key()?;
        cache.read(&key, host)
    });
    icon.unwrap_or_default()
}

pub(crate) fn store_site_icon(host: &str, png: &[u8]) {
    let Some(cache) = CACHE.get() else {
        return;
    };
    let Some(key) = crate::vault_access::icon_cache_key() else {
        tracing::debug!("site icon not stored: the vault is locked");
        return;
    };
    if let Err(error) = cache.write(&key, host, png) {
        tracing::warn!(%error, "site icon not stored");
    }
}

/// Changes with the stored icon of `host`; zero when there is none.
pub(crate) fn site_icon_stamp(host: &str) -> u64 {
    CACHE
        .get()
        .and_then(|cache| cache.stamp(&crate::vault_access::icon_cache_key()?, host))
        .unwrap_or_default()
}
