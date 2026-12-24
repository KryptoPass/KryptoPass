pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

// Renames a device; the name is kept only on this computer.
Controls.Dialog {
    id: root
    required property var host
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    modal: true
    title: KI18n.i18nc("@title:window", "Rename Device")
    width: Math.min(Kirigami.Units.gridUnit * 22, root.host.width - Kirigami.Units.gridUnit * 2)
    standardButtons: Controls.Dialog.NoButton
    onOpened: aliasField.forceActiveFocus()

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.mediumSpacing
        Controls.Label {
            text: KI18n.i18nc("@label:textbox", "Name")
        }
        Controls.TextField {
            id: aliasField
            Layout.fillWidth: true
            text: root.host.aliasDraft
            maximumLength: 64
            enabled: !root.host.controller.aliasBusy
            selectByMouse: true
            Accessible.name: KI18n.i18n("Device name")
            onTextEdited: root.host.aliasDraft = text
            onAccepted: {
                root.host.aliasDraft = text;
                root.host.saveAlias();
            }
        }
        Controls.Label {
            Layout.fillWidth: true
            text: KI18n.i18n("Only saved on this computer.")
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.disabledTextColor
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: root.host.controller.aliasError.length > 0
            text: root.host.controller.aliasError
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.negativeTextColor
        }
    }
    footer: Controls.DialogButtonBox {
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Remove Name")
            enabled: !root.host.controller.aliasBusy
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ResetRole
            onClicked: {
                root.host.aliasDraft = "";
                aliasField.text = "";
                root.host.saveAlias();
            }
        }
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Cancel")
            enabled: !root.host.controller.aliasBusy
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
            onClicked: root.close()
        }
        Controls.Button {
            text: root.host.controller.aliasBusy ? KI18n.i18nc("@info:progress", "Saving…") : KI18n.i18nc("@action:button", "Save")
            enabled: !root.host.controller.aliasBusy
            // Not AcceptRole: the dialog closes only after aliasSaved confirms the write.
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
            onClicked: {
                root.host.aliasDraft = aliasField.text;
                root.host.saveAlias();
            }
        }
    }
}
