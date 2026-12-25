pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

// Forget one device, or unpair them all; a lost device can also have its access revoked.
Controls.Dialog {
    id: root
    required property var host
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    modal: true
    title: root.host.resetRequested ? KI18n.i18nc("@title:window", "Unpair All Devices?") : KI18n.i18nc("@title:window", "Forget Device?")
    width: Math.min(Kirigami.Units.gridUnit * 24, root.host.width - Kirigami.Units.gridUnit * 2)
    standardButtons: Controls.Dialog.NoButton
    // Only a certificate whose private key is here can be taken back.
    readonly property bool canRevoke: !root.host.resetRequested && root.host.syncStanding(root.host.forgetTargetId).certified.some(id => root.host.keyStore.entries.some(key => key.hasSecret && String(key.id).toUpperCase() === id))
    // The box carries no meaning between devices: clear it each time the dialog opens.
    onOpened: revokeBox.checked = false
    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Controls.Label {
            Layout.fillWidth: true
            text: root.host.resetRequested ? KI18n.i18n("The names you gave them will be lost, and your phones keep what they already received. The ones connected now forget this computer too; on the others, forget it before pairing again.") : KI18n.i18n("“%1” will no longer connect or sync, but it keeps what it already received. If it is connected now, it forgets this computer too; if not, do it there before pairing again.", root.host.forgetTargetName)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
        }
        Controls.CheckBox {
            id: revokeBox
            objectName: "forgetRevoke"
            Layout.fillWidth: true
            visible: root.canRevoke
            text: KI18n.i18nc("@option:check", "Lost or stolen: revoke its access")
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: revokeBox.visible && revokeBox.checked
            text: KI18n.i18n("Your other devices will reject its changes too. This cannot be undone, and asks for your key's passphrase.")
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            color: Kirigami.Theme.disabledTextColor
        }
    }
    footer: Controls.DialogButtonBox {
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Cancel")
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
        }
        Controls.Button {
            text: root.host.resetRequested ? KI18n.i18nc("@action:button", "Unpair All") : KI18n.i18nc("@action:button", "Forget Device")
            icon.name: "edit-delete"
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.DestructiveRole
            onClicked: {
                if (root.host.resetRequested)
                    root.host.controller.resetPairingProfile();
                else {
                    root.host.syncMessageDeviceId = root.host.forgetTargetId;
                    root.host.controller.forgetDevice(root.host.forgetTargetId, root.canRevoke && revokeBox.checked);
                }
                root.close();
            }
        }
        onRejected: root.close()
    }
}
