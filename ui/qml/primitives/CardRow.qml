import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// A line of a card: an icon, what it is and a detail below. What is declared inside
// goes at the end.
RowLayout {
    id: root

    required property string iconName
    required property string title
    property string detail: ""
    readonly property real padding: Kirigami.Units.largeSpacing * 1.5

    Layout.fillWidth: true
    Layout.margins: padding
    spacing: padding

    Kirigami.Icon {
        source: root.iconName
        isMask: true
        color: Kirigami.Theme.textColor
        implicitWidth: Kirigami.Units.iconSizes.medium
        implicitHeight: Kirigami.Units.iconSizes.medium
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        Controls.Label {
            Layout.fillWidth: true
            text: root.title
            textFormat: Text.PlainText
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: text.length > 0
            text: root.detail
            textFormat: Text.PlainText
            color: Kirigami.Theme.disabledTextColor
            wrapMode: Text.Wrap
        }
    }
}
