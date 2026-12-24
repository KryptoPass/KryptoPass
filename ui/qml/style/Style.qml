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
}
