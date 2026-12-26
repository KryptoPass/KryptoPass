pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// The main action of a page, filled with the accent. The desktop style only
// outlines a highlighted button, which reads the same as a secondary one.
Controls.Button {
    id: root

    /// An arrow forward goes after the text, on the side it points to.
    property bool iconAfterText: false
    readonly property color ink: enabled ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.disabledTextColor

    highlighted: true
    leftPadding: Kirigami.Units.largeSpacing
    rightPadding: Kirigami.Units.largeSpacing
    topPadding: Kirigami.Units.mediumSpacing
    bottomPadding: Kirigami.Units.mediumSpacing
    Accessible.name: text

    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Item {
            Layout.fillWidth: true
        }
        Kirigami.Icon {
            visible: root.icon.name.length > 0 && !root.iconAfterText
            source: root.icon.name
            color: root.ink
            isMask: true
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: Kirigami.Units.iconSizes.small
        }
        Controls.Label {
            text: root.Kirigami.MnemonicData.richTextLabel
            textFormat: Text.StyledText
            color: root.ink
            horizontalAlignment: Text.AlignHCenter
            Accessible.ignored: true
        }
        Kirigami.Icon {
            visible: root.icon.name.length > 0 && root.iconAfterText
            source: root.icon.name
            color: root.ink
            isMask: true
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: Kirigami.Units.iconSizes.small
        }
        Item {
            Layout.fillWidth: true
        }
    }
    background: Rectangle {
        // The style's button calls this on its own background when Alt is pressed.
        function updateItem() {
        }

        radius: Kirigami.Units.cornerRadius
        // Gray until it can be used, so turning blue shows that it is ready.
        color: !root.enabled ? Qt.alpha(Kirigami.Theme.textColor, 0.08) : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.highlightColor, root.ink, root.down ? 0.2 : root.hovered ? 0.1 : 0)
        border.width: root.visualFocus ? 2 : 0
        border.color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.highlightColor, Kirigami.Theme.textColor, 0.6)
    }
}
