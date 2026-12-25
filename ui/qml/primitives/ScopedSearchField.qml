pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

// A search field with the scope selector built in, like a web search box. The scope and
// clear buttons have no frame, so the field keeps a single border. The default "all" searches the whole vault; a folder narrows it.
Controls.TextField {
    id: field

    property var folderRows: []
    property string scopeId: "all"
    // When false the field is a plain search box (no folder selector), e.g. for keys.
    property bool showScope: true
    // Shown dimmed after the placeholder; empty hides it.
    property string shortcutHint: ""
    signal scopeSelected(string folderId)

    readonly property bool isAll: scopeId === "all"
    readonly property var selectedFolder: (folderRows || []).find(folder => folder.id === scopeId) || null
    readonly property string scopeName: isAll ? KI18n.i18nc("@label search scope", "Whole vault") : scopeId === "favorites" ? KI18n.i18nc("@title vault scope", "Favorites") : selectedFolder ? selectedFolder.name : KI18n.i18nc("@label search scope", "Folder unavailable")

    leftPadding: (showScope ? leading.width + Kirigami.Units.smallSpacing : 0) + Kirigami.Units.largeSpacing
    rightPadding: (clearIcon.visible ? clearIcon.width + Kirigami.Units.smallSpacing : 0) + Kirigami.Units.largeSpacing
    verticalAlignment: Text.AlignVCenter

    // Reached with Tab and pressed with Space or Enter, like any button.
    component FieldButton: Controls.AbstractButton {
        id: button
        implicitWidth: Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.smallSpacing * 2
        focusPolicy: Qt.TabFocus
        Keys.onReturnPressed: click()
        Keys.onEnterPressed: click()
        background: Rectangle {
            radius: Kirigami.Units.cornerRadius
            color: button.hovered ? Kirigami.Theme.alternateBackgroundColor : "transparent"
            border.width: button.visualFocus ? 1 : 0
            border.color: Kirigami.Theme.focusColor
        }
        contentItem: Item {
            Kirigami.Icon {
                anchors.centerIn: parent
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
                source: button.icon.name
            }
        }
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }

    RowLayout {
        id: leading
        visible: field.showScope
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.topMargin: Kirigami.Units.smallSpacing
        anchors.bottomMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.smallSpacing

        FieldButton {
            id: scopeButton
            objectName: "searchScopeButton"
            Layout.fillHeight: true
            icon.name: field.isAll ? "view-list-details" : field.scopeId === "favorites" ? "rating" : field.selectedFolder && field.selectedFolder.icon ? field.selectedFolder.icon : "folder"
            onClicked: scopeMenu.popup(scopeButton, 0, scopeButton.height)
            Accessible.role: Accessible.ButtonDropDown
            Accessible.name: KI18n.i18nc("@label label and value", "Search scope: %1", field.scopeName)
            PlainToolTip {
                visible: (scopeButton.hovered || scopeButton.visualFocus) && !scopeMenu.visible
                delay: 0
                plainText: field.isAll ? KI18n.i18nc("@info:tooltip", "Searching the whole vault — pick a folder to narrow it") : KI18n.i18nc("@info:tooltip %1 is a folder", "Searching in “%1” — click to change", field.scopeName)
            }
        }
        Kirigami.Separator {
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
        }
    }

    FieldButton {
        id: clearIcon
        objectName: "searchClearButton"
        visible: field.text.length > 0
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.rightMargin: Kirigami.Units.smallSpacing
        anchors.topMargin: Kirigami.Units.smallSpacing
        anchors.bottomMargin: Kirigami.Units.smallSpacing
        icon.name: "edit-clear"
        onClicked: {
            field.clear();
            field.forceActiveFocus();
        }
        Accessible.name: KI18n.i18nc("@action:button", "Clear search")
    }

    TextMetrics {
        id: placeholderMetrics
        font: field.font
        text: field.placeholderText
    }
    // Part of the prompt, so it follows the placeholder and leaves with it on typing.
    Controls.Label {
        id: shortcutLabel
        x: field.leftPadding + Math.ceil(placeholderMetrics.advanceWidth) + Kirigami.Units.largeSpacing
        anchors.verticalCenter: parent.verticalCenter
        visible: text.length > 0 && field.text.length === 0 && x + width <= field.width - field.rightPadding
        text: field.shortcutHint
        textFormat: Text.PlainText
        font: Kirigami.Theme.smallFont
        color: Kirigami.Theme.disabledTextColor
        opacity: 0.7
    }

    Controls.Menu {
        id: scopeMenu

        Controls.MenuItem {
            text: KI18n.i18nc("@action:inmenu search scope", "Whole vault")
            icon.name: "view-list-details"
            checkable: true
            checked: field.isAll
            onTriggered: field.scopeSelected("all")
        }
        Controls.MenuItem {
            text: KI18n.i18nc("@title vault scope", "Favorites")
            icon.name: "rating"
            checkable: true
            checked: field.scopeId === "favorites"
            onTriggered: field.scopeSelected("favorites")
        }
        Controls.MenuSeparator {}
        Instantiator {
            model: field.folderRows
            delegate: Controls.MenuItem {
                id: folderItem
                required property var modelData
                text: "\u00a0".repeat(Math.min(12, modelData.depth || 0) * 2) + modelData.name
                icon.name: modelData.icon || "folder"
                checkable: true
                checked: modelData.id === field.scopeId
                onTriggered: field.scopeSelected(folderItem.modelData.id)
            }
            // "Whole vault", "Favorites" and the separator come first.
            onObjectAdded: function (index, object) {
                scopeMenu.insertItem(index + 3, object);
            }
            onObjectRemoved: function (index, object) {
                scopeMenu.removeItem(object);
            }
        }
    }
}
