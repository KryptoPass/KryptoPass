pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

// Only one device connects at a time: offers to view the active one instead.
Controls.Dialog {
    id: root
    required property var host
    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    modal: true
    title: KI18n.i18nc("@title:window", "One Connection at a Time")
    width: Math.min(Kirigami.Units.gridUnit * 24, root.host.width - Kirigami.Units.gridUnit * 2)
    contentItem: Controls.Label {
        text: KI18n.i18n("Disconnect “%1” to connect another device.", root.host.activeDeviceName)
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }
    footer: Controls.DialogButtonBox {
        Controls.Button {
            text: KI18n.i18nc("@action:button dismiss", "Cancel")
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
        }
        Controls.Button {
            text: KI18n.i18nc("@action:button", "View Connection")
            enabled: root.host.activeDevice !== null
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.AcceptRole
        }
        onAccepted: {
            if (root.host.activeDevice)
                root.host.openDevice(root.host.activeDevice);
            root.close();
        }
        onRejected: root.close()
    }
}
