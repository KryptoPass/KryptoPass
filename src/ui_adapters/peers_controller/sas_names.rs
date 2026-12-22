//! The names of the 64 comparison emoji, in the language of the app.

use kryptopass_i18n::i18nc;

/// The name of the emoji at `index` of the Matrix SAS catalog, translated.
pub(super) fn sas_name(index: u8) -> String {
    match index {
        0 => i18nc!("@info emoji to compare", "Dog"),
        1 => i18nc!("@info emoji to compare", "Cat"),
        2 => i18nc!("@info emoji to compare", "Lion"),
        3 => i18nc!("@info emoji to compare", "Horse"),
        4 => i18nc!("@info emoji to compare", "Unicorn"),
        5 => i18nc!("@info emoji to compare", "Pig"),
        6 => i18nc!("@info emoji to compare", "Elephant"),
        7 => i18nc!("@info emoji to compare", "Rabbit"),
        8 => i18nc!("@info emoji to compare", "Panda"),
        9 => i18nc!("@info emoji to compare", "Rooster"),
        10 => i18nc!("@info emoji to compare", "Penguin"),
        11 => i18nc!("@info emoji to compare", "Turtle"),
        12 => i18nc!("@info emoji to compare", "Fish"),
        13 => i18nc!("@info emoji to compare", "Octopus"),
        14 => i18nc!("@info emoji to compare", "Butterfly"),
        15 => i18nc!("@info emoji to compare", "Flower"),
        16 => i18nc!("@info emoji to compare", "Tree"),
        17 => i18nc!("@info emoji to compare", "Cactus"),
        18 => i18nc!("@info emoji to compare", "Mushroom"),
        19 => i18nc!("@info emoji to compare", "Globe"),
        20 => i18nc!("@info emoji to compare", "Moon"),
        21 => i18nc!("@info emoji to compare", "Cloud"),
        22 => i18nc!("@info emoji to compare", "Fire"),
        23 => i18nc!("@info emoji to compare", "Banana"),
        24 => i18nc!("@info emoji to compare", "Apple"),
        25 => i18nc!("@info emoji to compare", "Strawberry"),
        26 => i18nc!("@info emoji to compare", "Corn"),
        27 => i18nc!("@info emoji to compare", "Pizza"),
        28 => i18nc!("@info emoji to compare", "Cake"),
        29 => i18nc!("@info emoji to compare", "Heart"),
        30 => i18nc!("@info emoji to compare", "Smiley"),
        31 => i18nc!("@info emoji to compare", "Robot"),
        32 => i18nc!("@info emoji to compare", "Hat"),
        33 => i18nc!("@info emoji to compare", "Glasses"),
        34 => i18nc!("@info emoji to compare", "Spanner"),
        35 => i18nc!("@info emoji to compare", "Santa"),
        36 => i18nc!("@info emoji to compare", "Thumbs Up"),
        37 => i18nc!("@info emoji to compare", "Umbrella"),
        38 => i18nc!("@info emoji to compare", "Hourglass"),
        39 => i18nc!("@info emoji to compare", "Clock"),
        40 => i18nc!("@info emoji to compare", "Gift"),
        41 => i18nc!("@info emoji to compare", "Light Bulb"),
        42 => i18nc!("@info emoji to compare", "Book"),
        43 => i18nc!("@info emoji to compare", "Pencil"),
        44 => i18nc!("@info emoji to compare", "Paperclip"),
        45 => i18nc!("@info emoji to compare", "Scissors"),
        46 => i18nc!("@info emoji to compare", "Lock"),
        47 => i18nc!("@info emoji to compare", "Key"),
        48 => i18nc!("@info emoji to compare", "Hammer"),
        49 => i18nc!("@info emoji to compare", "Telephone"),
        50 => i18nc!("@info emoji to compare", "Flag"),
        51 => i18nc!("@info emoji to compare", "Train"),
        52 => i18nc!("@info emoji to compare", "Bicycle"),
        53 => i18nc!("@info emoji to compare", "Aeroplane"),
        54 => i18nc!("@info emoji to compare", "Rocket"),
        55 => i18nc!("@info emoji to compare", "Trophy"),
        56 => i18nc!("@info emoji to compare", "Ball"),
        57 => i18nc!("@info emoji to compare", "Guitar"),
        58 => i18nc!("@info emoji to compare", "Trumpet"),
        59 => i18nc!("@info emoji to compare", "Bell"),
        60 => i18nc!("@info emoji to compare", "Anchor"),
        61 => i18nc!("@info emoji to compare", "Headphones"),
        62 => i18nc!("@info emoji to compare", "Folder"),
        63 => i18nc!("@info emoji to compare", "Pin"),
        _ => String::new(),
    }
}

#[cfg(test)]
mod tests {
    /// The list follows the catalog of the pairing crate, entry by entry.
    #[test]
    fn names_match_the_catalog() {
        for entry in kryptopass_pairing::sas_emoji_catalog() {
            assert_eq!(super::sas_name(entry.index), entry.name);
        }
    }
}
