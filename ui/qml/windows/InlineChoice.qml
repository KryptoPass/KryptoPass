pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.extras as PlasmaExtras

// One of a few options, opened in place. A popup would be another window, and a
// PagePanel ends when it loses the keyboard.
ColumnLayout {
    id: root

    property string label: ""
    property var options: []
    property int currentIndex: 0
    property bool expanded: false
    readonly property int maxRows: 6
    readonly property int rowHeight: Math.round(Kirigami.Units.gridUnit * 1.6)

    signal chosen(int index)

    spacing: 0

    Controls.ItemDelegate {
        id: current
        Layout.fillWidth: true
        leftPadding: 0
        rightPadding: 0
        background: null
        hoverEnabled: true
        activeFocusOnTab: root.options.length > 1
        Accessible.name: root.label + " " + (root.options[root.currentIndex] ?? "")
        onClicked: root.expanded = !root.expanded && root.options.length > 1
        Keys.onSpacePressed: clicked()
        Keys.onDownPressed: root.move(1)
        Keys.onUpPressed: root.move(-1)

        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing
            Controls.Label {
                Layout.fillWidth: true
                visible: root.label.length > 0
                text: root.label
            }
            Controls.Label {
                Layout.fillWidth: root.label.length === 0
                Layout.maximumWidth: root.width * 0.8
                text: root.options[root.currentIndex] ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                font.underline: current.visualFocus
            }
            Kirigami.Icon {
                visible: root.options.length > 1
                source: root.expanded ? "arrow-up" : "arrow-down"
                opacity: current.hovered ? 1 : 0.7
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
            }
        }
    }
    ListView {
        id: list
        Layout.fillWidth: true
        visible: root.expanded
        implicitHeight: Math.min(contentHeight, root.maxRows * root.rowHeight)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: root.currentIndex
        highlightMoveDuration: 0
        highlight: PlasmaExtras.Highlight {}
        model: root.options
        delegate: Controls.ItemDelegate {
            id: row
            required property int index
            required property string modelData
            width: ListView.view.width
            height: root.rowHeight
            background: null
            focusPolicy: Qt.NoFocus
            contentItem: Controls.Label {
                text: row.modelData
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                verticalAlignment: Text.AlignVCenter
            }
            onClicked: {
                root.expanded = false;
                root.chosen(index);
            }
        }
        Controls.ScrollBar.vertical: Controls.ScrollBar {}
    }

    function move(by) {
        const next = root.currentIndex + by;
        if (next >= 0 && next < root.options.length)
            root.chosen(next);
    }
}
