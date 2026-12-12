pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

RowLayout {
    id: root

    required property Controls.Action editAction
    required property Controls.Action favoriteAction
    required property Controls.Action moveAction
    required property Controls.Action trashAction
    required property Controls.Action restoreAction
    required property Controls.Action deleteAction
    required property bool trashed
    required property bool hasRelatedEntry
    required property bool locked
    required property bool busy
    required property bool editorBusy

    signal createRelatedEntryRequested

    spacing: Kirigami.Units.smallSpacing
    Accessible.role: Accessible.ToolBar
    Accessible.name: KI18n.i18n("Item actions")

    Controls.ToolButton {
        action: root.editAction
        visible: !root.trashed
        display: Controls.AbstractButton.TextBesideIcon
    }
    // Not bound to the checkable action: a checked tool button is drawn pressed, which
    // made the star look set on every item. The icon alone tells the state.
    Controls.ToolButton {
        readonly property bool favorite: root.favoriteAction.checked
        visible: !root.trashed
        enabled: root.favoriteAction.enabled
        display: Controls.AbstractButton.IconOnly
        text: favorite ? KI18n.i18nc("@action:button", "Remove from Favorites") : KI18n.i18nc("@action:button", "Add to Favorites")
        icon.name: favorite ? "rating" : "rating-unrated"
        icon.color: favorite ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.textColor
        Accessible.name: text
        onClicked: root.favoriteAction.trigger()
        Controls.ToolTip.visible: hovered || visualFocus
        Controls.ToolTip.text: text
    }
    Controls.ToolButton {
        action: root.restoreAction
        visible: root.trashed
        display: Controls.AbstractButton.TextBesideIcon
        Accessible.name: text
        Controls.ToolTip.visible: hovered || visualFocus
        Controls.ToolTip.text: text
    }
    Controls.ToolButton {
        visible: !root.trashed
        display: Controls.AbstractButton.IconOnly
        text: KI18n.i18nc("@action:button", "More Actions")
        icon.name: "overflow-menu"
        Accessible.name: text
        onClicked: moreMenu.popup()
        Controls.ToolTip.visible: hovered || visualFocus
        Controls.ToolTip.text: text
        Controls.Menu {
            id: moreMenu
            Controls.MenuItem {
                action: root.moveAction
            }
            Controls.MenuItem {
                objectName: "createRelatedEntryButton"
                text: KI18n.i18nc("@action:button", "Create Linked Item")
                icon.name: "link"
                visible: !root.hasRelatedEntry
                height: visible ? implicitHeight : 0
                enabled: !root.locked && !root.busy && !root.editorBusy
                Accessible.name: KI18n.i18n("Create an item linked to this one")
                onTriggered: root.createRelatedEntryRequested()
            }
        }
    }
    Controls.ToolSeparator {}
    Controls.ToolButton {
        action: root.trashAction
        visible: !root.trashed
        display: Controls.AbstractButton.IconOnly
        Accessible.name: text
        Controls.ToolTip.visible: hovered || visualFocus
        Controls.ToolTip.text: text
    }
    Controls.ToolButton {
        action: root.deleteAction
        visible: root.trashed
        display: Controls.AbstractButton.IconOnly
        Accessible.name: text
        Controls.ToolTip.visible: hovered || visualFocus
        Controls.ToolTip.text: text
    }
}
