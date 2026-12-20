//! Bounded cache and KRunner wire encoding for item icons.

use std::collections::HashMap;

use kryptopass_bus::Icon;
use zbus::zvariant::{OwnedValue, StructureBuilder, Value};

/// How many rasters stay cached in the runner process; each is at most 16 KiB.
const MAX_CACHED_ICONS: usize = 256;

#[derive(Clone, Debug)]
pub struct RasterIcon {
    width: u32,
    height: u32,
    rgba: Vec<u8>,
}

impl RasterIcon {
    /// KRunner reads `icon-data` as a struct `(iiibiiay)`; RGB/RGBA 8-bit only.
    fn icon_data(&self) -> Option<OwnedValue> {
        let width = i32::try_from(self.width).ok()?;
        let height = i32::try_from(self.height).ok()?;
        let row_stride = i32::try_from(self.width.checked_mul(4)?).ok()?;
        let structure = StructureBuilder::new()
            .add_field(width)
            .add_field(height)
            .add_field(row_stride)
            .add_field(true)
            .add_field(8_i32)
            .add_field(4_i32)
            .add_field(self.rgba.clone())
            .build()
            .ok()?;
        OwnedValue::try_from(Value::Structure(structure)).ok()
    }
}

#[derive(Clone, Debug)]
pub enum CachedIcon {
    Theme(String),
    Raster(RasterIcon),
}

impl CachedIcon {
    pub fn from_bus(icon: Icon) -> Option<Self> {
        if icon.valid_theme() {
            Some(Self::Theme(icon.name))
        } else if icon.valid_raster() {
            Some(Self::Raster(RasterIcon {
                width: icon.width,
                height: icon.height,
                rgba: icon.rgba,
            }))
        } else {
            None
        }
    }

    /// KRunner match icon name and optional `icon-data` property.
    pub fn match_icon(&self, fallback: &str) -> (String, Option<OwnedValue>) {
        match self {
            Self::Theme(name) => (name.clone(), None),
            Self::Raster(raster) => match raster.icon_data() {
                Some(data) => (fallback.to_owned(), Some(data)),
                None => (fallback.to_owned(), None),
            },
        }
    }
}

#[derive(Default)]
pub struct IconCache {
    entries: HashMap<String, CachedIcon>,
}

impl IconCache {
    pub fn clear(&mut self) {
        self.entries.clear();
    }

    pub fn get(&self, key: &str) -> Option<CachedIcon> {
        self.entries.get(key).cloned()
    }

    pub fn insert(&mut self, key: String, icon: CachedIcon) {
        if self.entries.len() >= MAX_CACHED_ICONS && !self.entries.contains_key(&key) {
            self.entries.clear();
        }
        self.entries.insert(key, icon);
    }
}
