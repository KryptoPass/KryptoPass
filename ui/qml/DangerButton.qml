import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

/// A button for an action that cannot be undone: negative text and icon tint,
/// so it never looks like the safe actions above it.
Controls.Button {
    icon.color: enabled ? Kirigami.Theme.negativeTextColor : Kirigami.Theme.disabledTextColor
    palette.buttonText: Kirigami.Theme.negativeTextColor
}
