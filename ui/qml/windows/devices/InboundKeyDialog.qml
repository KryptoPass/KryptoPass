pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// Phone → Desktop key offer: shows the fingerprint, assessment and progress; the human decides.
Controls.Dialog {
    id: root
    required property var host
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    title: KI18n.i18nc("@title:window", "Receive Key from Phone")
    width: Math.min(Kirigami.Units.gridUnit * 28, root.host.width - Kirigami.Units.gridUnit * 2)
    standardButtons: Controls.Dialog.NoButton
    readonly property var transfer: root.host.inboundTransfer
    readonly property string phase: String(transfer.phase || "")
    readonly property bool working: ["assessing", "importing", "verifying", "confirming"].includes(phase)

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.mediumSpacing
        Controls.Label {
            Layout.fillWidth: true
            text: KI18n.i18n("From: %1", String(root.transfer.deviceName || ""))
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Controls.Label {
            Layout.fillWidth: true
            text: KI18n.i18n("Accept only if this fingerprint matches the one on the phone.")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Controls.Label {
            Layout.fillWidth: true
            text: String(root.transfer.fingerprint || "")
            textFormat: Text.PlainText
            font.family: Style.monospaceFamily
            wrapMode: Text.WrapAnywhere
            Accessible.name: KI18n.i18n("Key fingerprint")
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: String(root.transfer.assessmentMessage || "").length > 0
            type: ["new", "add_secret", "merge"].includes(String(root.transfer.assessment || "")) ? Kirigami.MessageType.Information : Kirigami.MessageType.Warning
            text: String(root.transfer.assessmentMessage || "")
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: root.transfer.canDecide === true
            text: KI18n.i18n("The private key will be added to GnuPG on this computer. You may be asked for its passphrase.")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            color: Kirigami.Theme.disabledTextColor
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Controls.BusyIndicator {
                running: root.working
                visible: running
                implicitWidth: Kirigami.Units.iconSizes.small
                implicitHeight: implicitWidth
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.host.inboundPhaseLabel(root.transfer)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.bold: true
            }
        }
        Controls.ProgressBar {
            Layout.fillWidth: true
            visible: root.phase === "receiving"
            from: 0
            to: Math.max(1, Number(root.transfer.total || 0))
            value: Number(root.transfer.received || 0)
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: String(root.transfer.message || "").length > 0
            type: root.transfer.error === true ? Kirigami.MessageType.Error : (root.phase === "complete" ? Kirigami.MessageType.Positive : Kirigami.MessageType.Information)
            text: String(root.transfer.message || "")
        }
    }
    footer: Controls.DialogButtonBox {
        Controls.Button {
            visible: root.transfer.canDecide === true || root.phase === "assessing"
            text: KI18n.i18nc("@action:button", "Reject")
            icon.name: "dialog-cancel"
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
            onClicked: root.host.controller.rejectInboundKeyTransfer()
        }
        Controls.Button {
            visible: root.transfer.canDecide === true
            text: KI18n.i18nc("@action:button", "Accept and Import")
            icon.name: "document-import"
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
            onClicked: root.host.controller.acceptInboundKeyTransfer()
        }
        Controls.Button {
            visible: root.transfer.finished === true
            text: KI18n.i18nc("@action:button", "Close")
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
            onClicked: root.host.controller.dismissInboundKeyTransfer()
        }
    }
}
