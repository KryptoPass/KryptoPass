pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// Keys stacked as rows to pick one of them, or several with `multiple`, without a
// popup over the page.
Rectangle {
    id: root

    required property var keys
    required property IdentityWording wording
    property string selectedId: ""

    /// Several can be checked: `selectedIds` says which, and `picked` asks to toggle one.
    property bool multiple: false
    property var selectedIds: []
    /// Row of the arrow keys while several can be checked.
    property int cursor: 0

    signal picked(string id)

    readonly property int selectedIndex: keys.findIndex(key => key.id === selectedId)
    readonly property real rowHeight: Math.ceil(nameMetrics.height + detailMetrics.height + Kirigami.Units.mediumSpacing * 2 + Kirigami.Units.smallSpacing / 2)
    // With more than four keys, the row cut in half shows that the list scrolls.
    readonly property real visibleRows: keys.length > 4 ? 3.5 : keys.length

    function pick(index) {
        if (index >= 0 && index < keys.length)
            picked(keys[index].id);
    }

    function step(change) {
        if (multiple)
            cursor = Math.max(0, Math.min(keys.length - 1, cursor + change));
        else
            pick(selectedIndex + change);
    }

    function isSelected(index) {
        return multiple ? selectedIds.includes(keys[index]?.id) : index === selectedIndex;
    }

    implicitHeight: rowHeight * visibleRows + border.width * 2
    radius: Kirigami.Units.cornerRadius
    color: Kirigami.Theme.backgroundColor
    opacity: enabled ? 1 : 0.6
    // Neutral even with focus: the card around it already has the accent.
    border.width: 1
    border.color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, view.activeFocus ? 0.5 : 0.2)

    FontMetrics {
        id: nameMetrics
        font: Kirigami.Theme.defaultFont
    }
    FontMetrics {
        id: detailMetrics
        font: Kirigami.Theme.smallFont
    }

    ListView {
        id: view
        anchors.fill: parent
        anchors.margins: root.border.width
        clip: true
        model: root.keys
        currentIndex: root.multiple ? root.cursor : root.selectedIndex
        highlightMoveDuration: 0
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        keyNavigationEnabled: false
        Keys.onUpPressed: root.step(-1)
        Keys.onDownPressed: root.step(1)
        Keys.onSpacePressed: {
            if (root.multiple)
                root.pick(root.cursor);
        }
        Accessible.role: Accessible.List
        Accessible.name: root.multiple ? KI18n.i18nc("@label:listbox", "Keys that can open the backup") : KI18n.i18nc("@label:listbox", "Existing key")

        Controls.ScrollBar.vertical: Controls.ScrollBar {
            id: scrollBar
            policy: root.keys.length > root.visibleRows ? Controls.ScrollBar.AlwaysOn : Controls.ScrollBar.AlwaysOff
        }

        delegate: Controls.AbstractButton {
            id: row

            required property var modelData
            required property int index
            readonly property bool current: root.isSelected(index)
            readonly property string email: modelData.email || KI18n.i18n("No email")
            readonly property string shortId: root.wording.shortId(modelData.id)
            readonly property string facts: root.wording.keyFacts(modelData.subkeys?.[0])

            width: ListView.view.width - (scrollBar.policy === Controls.ScrollBar.AlwaysOn ? scrollBar.width : 0)
            height: root.rowHeight
            leftPadding: Kirigami.Units.largeSpacing
            rightPadding: Kirigami.Units.largeSpacing
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            text: modelData.title
            Accessible.role: Accessible.ListItem
            Accessible.name: [text, email, facts, shortId].filter(part => !!part).join(", ")
            Accessible.selected: current
            Accessible.checkable: root.multiple
            Accessible.checked: current
            onClicked: {
                view.forceActiveFocus(Qt.MouseFocusReason);
                root.cursor = index;
                root.pick(index);
            }

            background: Rectangle {
                radius: root.radius
                border.width: root.multiple && view.activeFocus && row.index === root.cursor ? 1 : 0
                border.color: Kirigami.Theme.focusColor
                color: row.current ? Qt.alpha(Kirigami.Theme.highlightColor, 0.15) : row.hovered ? Qt.alpha(Kirigami.Theme.textColor, 0.06) : "transparent"

                // The tint of the selected row already separates it from its neighbors.
                Rectangle {
                    visible: row.index < root.keys.length - 1 && !row.current && !root.isSelected(row.index + 1)
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: row.leftPadding
                    anchors.rightMargin: row.rightPadding
                    height: 1
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.08)
                }
            }
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing / 2
                    RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Controls.Label {
                            Layout.fillWidth: true
                            text: row.text
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            Accessible.ignored: true
                        }
                        Controls.Label {
                            text: row.shortId
                            textFormat: Text.PlainText
                            font: Kirigami.Theme.fixedWidthFont
                            color: Kirigami.Theme.disabledTextColor
                            Accessible.ignored: true
                        }
                    }
                    RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Controls.Label {
                            Layout.fillWidth: true
                            text: row.email
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                            font: Kirigami.Theme.smallFont
                            color: Kirigami.Theme.disabledTextColor
                            Accessible.ignored: true
                        }
                        Controls.Label {
                            text: row.facts
                            textFormat: Text.PlainText
                            font: Kirigami.Theme.smallFont
                            color: Kirigami.Theme.disabledTextColor
                            Accessible.ignored: true
                        }
                    }
                }
                Kirigami.Icon {
                    // Keeps its place in every row, so the columns line up.
                    opacity: row.current ? 1 : 0
                    source: "checkmark"
                    color: Kirigami.Theme.highlightColor
                    isMask: true
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }
            }
        }
    }
}
