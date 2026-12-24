pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// Items another device deleted, kept on this computer for 30 days. Restoring one creates a new item.
Controls.Dialog {
    id: root

    required property SecretStore storeAdapter
    // Names a device from its identifier.
    required property var deviceNameFor
    readonly property var controller: storeAdapter.controller
    readonly property bool loaded: controller.deletedJson.length > 0
    readonly property var rows: loaded ? JSON.parse(controller.deletedJson) : []
    // The row asking to confirm its deletion.
    property string confirming: ""

    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(Kirigami.Units.gridUnit * 30, parent ? parent.width - Kirigami.Units.gridUnit * 2 : 480)
    modal: true
    title: KI18n.i18nc("@title:window", "Deleted on Other Devices")
    standardButtons: Controls.Dialog.Close
    onAboutToShow: {
        confirming = "";
        controller.loadDeleted();
    }
    onClosed: controller.closeDeleted()

    readonly property Connections controllerConnections: Connections {
        target: root.controller
        enabled: root.opened
        function onOperationSucceeded() {
            root.confirming = "";
            root.controller.loadDeleted();
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: root.controller.errorMessage.length > 0
            type: Kirigami.MessageType.Error
            text: root.controller.errorMessage
        }
        Controls.BusyIndicator {
            Layout.alignment: Qt.AlignHCenter
            visible: !root.loaded && root.controller.busy
            running: visible
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: root.loaded && root.rows.length === 0
            text: KI18n.i18n("Nothing was deleted on another device in the last 30 days.")
            wrapMode: Text.Wrap
            color: Kirigami.Theme.disabledTextColor
        }
        Controls.ScrollView {
            id: scroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.rows.length > 0
            contentWidth: availableWidth
            implicitHeight: Math.min(column.implicitHeight, Kirigami.Units.gridUnit * 20)
            clip: true
            ColumnLayout {
                id: column
                width: scroll.availableWidth
                spacing: Kirigami.Units.largeSpacing
                Repeater {
                    model: root.rows
                    delegate: RowLayout {
                        id: row
                        required property var modelData
                        readonly property bool asking: root.confirming === modelData.version
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Controls.Label {
                                Layout.fillWidth: true
                                text: row.modelData.title || KI18n.i18n("No name")
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                text: KI18n.i18nc("@info device and date of a deletion", "%1 · %2", root.deviceNameFor(row.modelData.device), Qt.formatDateTime(new Date(row.modelData.at), "dd MMM yyyy, HH:mm"))
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                font: Kirigami.Theme.smallFont
                                color: Kirigami.Theme.disabledTextColor
                            }
                        }
                        Controls.Button {
                            visible: !row.asking
                            text: KI18n.i18nc("@action:button", "Restore")
                            icon.name: "edit-undo"
                            enabled: !root.controller.busy
                            onClicked: root.controller.restoreDeleted(row.modelData.version)
                        }
                        Controls.ToolButton {
                            visible: !row.asking
                            text: KI18n.i18nc("@action:button", "Delete Permanently")
                            display: Controls.AbstractButton.IconOnly
                            icon.name: "edit-delete"
                            enabled: !root.controller.busy
                            Controls.ToolTip.visible: hovered || visualFocus
                            Controls.ToolTip.text: text
                            onClicked: root.confirming = row.modelData.version
                        }
                        Controls.Button {
                            visible: row.asking
                            text: KI18n.i18nc("@action:button", "Cancel")
                            onClicked: root.confirming = ""
                        }
                        Controls.Button {
                            visible: row.asking
                            text: KI18n.i18nc("@action:button", "Delete Permanently")
                            icon.name: "edit-delete"
                            enabled: !root.controller.busy
                            onClicked: root.controller.forgetDeleted(row.modelData.version)
                        }
                    }
                }
            }
        }
    }
}
