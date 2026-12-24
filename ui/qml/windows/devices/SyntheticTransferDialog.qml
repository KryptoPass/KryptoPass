pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// Confirms sending the synthetic test key to a phone, then tracks the single transfer.
Controls.Dialog {
    id: root
    required property var host
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    modal: true
    padding: Kirigami.Units.largeSpacing
    spacing: 0
    title: KI18n.i18nc("@title:window", "Confirm Sending the Test Key")
    width: Math.min(Kirigami.Units.gridUnit * 26, root.host.width - Kirigami.Units.gridUnit * 2)
    standardButtons: Controls.Dialog.NoButton
    property string deviceId: ""
    property string connectionGeneration: ""
    property string recipient: ""
    property string fingerprint: ""
    property bool approved: false
    readonly property var transferDevice: root.host.devices.find(device => String(device.deviceId || "") === root.deviceId) || ({})
    readonly property string transferPhase: String(transferDevice.syntheticTransferPhase || "ready")
    readonly property bool canConfirm: transferDevice.connection === "connected" && String(transferDevice.connectionGeneration) === root.connectionGeneration && transferPhase === "ready" && !root.host.controller.busy && !root.host.controller.syncBusy && !root.host.controller.maintenanceBusy && !root.host.controller.syntheticTransferPreparing
    readonly property bool transferPending: root.host.controller.syntheticTransferPreparing || ["waiting_acceptance", "sending", "waiting_receipt"].includes(transferPhase)

    onClosed: {
        if (approved && transferPending) {
            approved = false;
            console.info("Key transfer cancel from approval dialog closed");
            root.host.controller.cancelSyntheticKeyTransfer();
        }
    }
    onRejected: close()

    contentItem: Controls.ScrollView {
        id: approvalScroll
        contentWidth: availableWidth
        implicitHeight: Math.min(approvalContent.implicitHeight, Math.max(Kirigami.Units.gridUnit * 6, root.host.height - Kirigami.Units.gridUnit * 9))
        clip: true
        ColumnLayout {
            id: approvalContent
            width: approvalScroll.availableWidth
            spacing: Kirigami.Units.largeSpacing
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Controls.Label {
                    Layout.fillWidth: true
                    text: KI18n.i18n("Recipient: %1", root.recipient)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: KI18n.i18n("Full fingerprint of the synthetic OpenPGP identity:")
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: root.fingerprint
                    textFormat: Text.PlainText
                    font.family: Style.monospaceFamily
                    wrapMode: Text.WrapAnywhere
                    Accessible.name: KI18n.i18n("Full fingerprint of the test key")
                }
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !root.approved
                type: Kirigami.MessageType.Warning
                text: KI18n.i18n("Only the synthetic test key will be sent, after Android accepts it. This confirmation authorizes a single transfer for this session.")
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !root.approved && (root.transferDevice.connection !== "connected" || String(root.transferDevice.connectionGeneration) !== root.connectionGeneration)
                type: Kirigami.MessageType.Warning
                text: KI18n.i18n("The connection or the key changed. Close this confirmation and choose the key again.")
            }
            Controls.BusyIndicator {
                Layout.alignment: Qt.AlignHCenter
                visible: root.host.controller.syntheticTransferPreparing || root.transferPending
                running: visible
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: root.approved
                text: root.host.controller.syntheticTransferPreparing ? KI18n.i18nc("@info:progress", "Preparing the test key in GnuPG…") : root.host.syntheticTransferLabel(root.transferPhase)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: root.approved && root.host.controller.syntheticTransferError.length > 0
                type: Kirigami.MessageType.Error
                text: root.host.controller.syntheticTransferError
            }
        }
    }
    footer: Controls.DialogButtonBox {
        padding: root.padding
        spacing: Kirigami.Units.smallSpacing * 2
        Controls.Button {
            text: root.approved ? (root.transferPending ? KI18n.i18nc("@action:button", "Cancel Transfer") : KI18n.i18nc("@action:button", "Close")) : KI18n.i18nc("@action:button", "Cancel")
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
            onClicked: {
                if (root.approved && root.transferPending) {
                    console.info("Key transfer cancel from approval dialog cancel button");
                    root.host.controller.cancelSyntheticKeyTransfer();
                }
                root.approved = false;
                root.close();
            }
        }
        Controls.Button {
            enabled: root.approved ? !root.transferPending : root.canConfirm
            text: !root.approved ? KI18n.i18nc("@action:button", "Confirm and Send") : root.host.controller.syntheticTransferPreparing ? KI18n.i18nc("@info:progress", "Preparing…") : root.transferPending ? KI18n.i18nc("@info:progress", "Sending…") : root.canConfirm ? KI18n.i18nc("@action:button", "Retry") : KI18n.i18nc("@action:button", "Back to Device")
            icon.name: root.approved && !root.transferPending ? (root.canConfirm ? "view-refresh" : "go-previous") : "mail-send"
            // ActionRole keeps the dialog open: AcceptRole would close it, and closing
            // an approved, pending transfer cancels it in onClosed.
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
            onClicked: {
                if (root.approved && !root.transferPending && !root.canConfirm) {
                    root.host.selectedDeviceId = root.deviceId;
                    root.approved = false;
                    root.close();
                    return;
                }
                if (!root.canConfirm)
                    return;
                root.approved = true;
                root.host.controller.startSyntheticKeyTransfer(root.deviceId, root.connectionGeneration, root.fingerprint);
            }
        }
        onRejected: root.close()
    }
}
