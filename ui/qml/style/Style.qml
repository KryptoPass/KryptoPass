pragma Singleton
import QtQuick

// App-specific design tokens layered on top of Kirigami.Units (spacing, sizes) and
// Kirigami.Theme (colours). Put a value here when it repeats across components and is
// not already a Kirigami unit or theme colour; keep one source of truth per token.
QtObject {
    // Fingerprints, device IDs and single-use codes render in one fixed-width family.
    readonly property string monospaceFamily: "monospace"

    // The small round connection/status dot beside a device or peer.
    readonly property int statusDotSize: 8

    // Content spacing scale for app surfaces (forms, detail sections) where raw pixel
    // gaps had drifted apart. General chrome keeps using Kirigami.Units; reach for these
    // only for in-content layout, and always a named step so the same role gets one gap.
    readonly property int spacingHairline: 2
    readonly property int spacingXs: 4
    readonly property int spacingS: 6
    readonly property int spacingM: 8
    readonly property int spacingL: 12
    readonly property int spacingXl: 16
    readonly property int spacing2xl: 24
}
