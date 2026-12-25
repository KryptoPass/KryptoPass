import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// A tooltip for text that comes from somewhere else: key names, folders, websites.
// The style's own reads markup in `text`, so this one leaves it empty.
Controls.ToolTip {
    id: control

    property string plainText: ""

    delay: Kirigami.Units.toolTipDelay

    contentItem: Item {
        implicitWidth: Math.min(Math.ceil(label.implicitWidth), Kirigami.Units.gridUnit * 14)
        implicitHeight: label.implicitHeight

        Controls.Label {
            id: label
            width: parent.width
            text: control.plainText
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
}
