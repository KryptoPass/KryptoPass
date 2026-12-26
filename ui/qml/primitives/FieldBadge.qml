pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

Rectangle {
    id: root

    property string text: ""
    property color ink: Kirigami.Theme.neutralTextColor
    property real fillOpacity: 0.15

    visible: text.length > 0
    implicitWidth: badgeLabel.implicitWidth + Kirigami.Units.smallSpacing * 2
    implicitHeight: badgeLabel.implicitHeight + 2
    color: Qt.alpha(ink, fillOpacity)
    radius: height / 2
    Accessible.role: Accessible.StaticText
    Accessible.name: text

    Controls.Label {
        id: badgeLabel
        anchors.centerIn: parent
        text: root.text
        color: root.ink
        font: Kirigami.Theme.smallFont
        Accessible.ignored: true
    }
}
