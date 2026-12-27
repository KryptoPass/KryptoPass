pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Templates as Templates
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.components as Components
import org.kde.plasma.extras as PlasmaExtras
import org.kryptopass.desktop

// The accounts to choose from in a PagePanel.
ListView {
    id: root

    required property PagePanel panel
    // `{name, address, detail, exact}`; a line goes where those that are `exact` end.
    // `entry` is the one of the vault that it is, or else `icon` names what it is.
    property var rows: []
    required property SecretStore store
    // The rest scrolls.
    property int maxRows: 8
    // Once the pointer leaves, the row goes back to the one of the keyboard: there
    // is more to point at, and the way there crosses other rows.
    property bool pointerPasses: false
    property int settled: -1
    property bool pointed: false
    readonly property int rowHeight: Math.round(Kirigami.Units.gridUnit * 2.1)

    signal chosen(int index)

    onCurrentIndexChanged: {
        if (!pointed)
            settled = currentIndex;
        pointed = false;
    }
    HoverHandler {
        property point start
        onPointChanged: {
            if (Math.abs(point.scenePosition.x - start.x) + Math.abs(point.scenePosition.y - start.y) > 3)
                root.panel.pointerMoved = true;
        }
        onHoveredChanged: {
            start = point.scenePosition;
            if (!hovered && root.pointerPasses)
                root.currentIndex = root.settled;
        }
    }

    function detailOf(account) {
        return [account.address, account.detail].filter(text => text).join(" · ");
    }

    implicitHeight: Math.min(contentHeight, maxRows * rowHeight)
    onHeightChanged: positionViewAtIndex(currentIndex, ListView.Contain)
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    keyNavigationWraps: true
    highlightMoveDuration: 0
    highlightResizeDuration: 0
    highlight: PlasmaExtras.Highlight {}
    model: rows

    // Thin and over the margin, and always there when something is out of view.
    // Without the desktop style, which draws a whole column.
    Controls.ScrollBar.vertical: Templates.ScrollBar {
        id: bar
        visible: size < 1
        hoverEnabled: true
        minimumSize: 0.1
        implicitWidth: Kirigami.Units.smallSpacing * 2
        padding: 1
        contentItem: Rectangle {
            implicitWidth: Kirigami.Units.smallSpacing
            radius: width / 2
            color: Kirigami.Theme.textColor
            opacity: bar.pressed ? 0.6 : bar.hovered ? 0.45 : 0.25
        }
    }

    delegate: Controls.ItemDelegate {
        id: row
        required property int index
        required property var modelData
        readonly property var entry: modelData.entry ? root.store.entries.find(entry => entry.id === modelData.entry) ?? null : null
        readonly property bool pictured: !!modelData.entry || !!modelData.icon
        readonly property int pictureSize: Kirigami.Units.iconSizes.medium - Kirigami.Units.smallSpacing

        function point() {
            if (hovered && root.panel.pointerMoved && root.currentIndex !== index) {
                root.pointed = true;
                root.currentIndex = index;
            }
        }

        width: ListView.view.width
        height: root.rowHeight
        enabled: root.panel.ready
        focusPolicy: Qt.NoFocus
        hoverEnabled: true
        background: null
        topPadding: 0
        bottomPadding: 0
        leftPadding: Kirigami.Units.mediumSpacing
        rightPadding: bar.visible ? Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing : Kirigami.Units.largeSpacing
        Accessible.name: [modelData.name, modelData.address, modelData.detail].filter(text => text).join(", ")
        onHoveredChanged: point()
        onClicked: root.chosen(index)

        Connections {
            target: root.panel
            function onPointerMovedChanged() {
                row.point();
            }
        }

        // As in KRunner, a line where another kind begins: here, the accounts of
        // another address.
        Kirigami.Separator {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            visible: row.index > 0 && !row.modelData.exact && !!root.rows[row.index - 1]?.exact
            opacity: 0.5
        }

        contentItem: RowLayout {
            spacing: Kirigami.Units.largeSpacing

            // As in the list of the vault.
            EntryIcon {
                Layout.preferredWidth: row.pictureSize
                Layout.preferredHeight: row.pictureSize
                visible: row.pictured
                iconSize: Kirigami.Units.iconSizes.smallMedium
                entryIcon: row.entry?.icon ?? null
                imageSource: row.entry?.iconSource ?? ""
                fallbackIcon: row.modelData.icon ?? root.store.kindIcon(row.entry?.kind ?? "login")
            }
            // Somebody without an entry yet.
            Components.Avatar {
                visible: !row.pictured
                name: row.modelData.name
                implicitWidth: row.pictureSize
                implicitHeight: row.pictureSize
                Accessible.ignored: true
            }
            Controls.Label {
                Layout.fillWidth: true
                text: row.modelData.name
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                color: Kirigami.Theme.textColor
            }
            Controls.Label {
                Layout.maximumWidth: row.width * 0.6
                horizontalAlignment: Text.AlignRight
                visible: text.length > 0
                text: root.detailOf(row.modelData)
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                opacity: 0.6
                color: Kirigami.Theme.textColor
            }
        }
    }
}
