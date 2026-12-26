import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// What to know before saving a private key to a file: which key, what the file is
// for and whether a passphrase protects it.
ColumnLayout {
    id: root

    required property KeyStore keyStore
    property string fingerprint: ""
    property alias understood: understoodCheck.checked
    /// "passphrase", "nothing" or "unknown"; empty while it is being checked.
    property string protection: ""
    readonly property var key: keyStore.entries.find(entry => entry.id.toUpperCase() === fingerprint.toUpperCase()) || null

    /// Starts over for a key.
    function show(keyFingerprint) {
        fingerprint = keyFingerprint;
        understood = false;
        protection = "";
        keyStore.controller.checkProtection(keyFingerprint);
    }

    /// Name offered for the file.
    function suggestedName() {
        return KI18n.i18nc("@item file name, without spaces; %1 is a date", "KryptoPass_private-key_%1", Qt.formatDate(new Date(), "yyyy-MM-dd")) + ".gpg";
    }

    spacing: Kirigami.Units.largeSpacing * 2

    Connections {
        target: root.keyStore.controller
        function onProtectionChecked(fingerprint, protection) {
            if (fingerprint.toUpperCase() === root.fingerprint.toUpperCase())
                root.protection = protection;
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: keyRow.implicitHeight + keyRow.spacing * 2
        radius: Kirigami.Units.cornerRadius
        color: "transparent"
        border.width: 1
        border.color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
        // Laid out as the keys of KeyChoiceList.
        RowLayout {
            id: keyRow
            anchors.fill: parent
            anchors.margins: spacing
            spacing: Kirigami.Units.largeSpacing * 1.5
            Kirigami.Icon {
                source: "qrc:/org/kryptopass/desktop/icons/key-symbolic.svg"
                isMask: true
                color: Kirigami.Theme.textColor
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: Kirigami.Units.iconSizes.medium
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing / 2
                RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        text: root.key?.title || KI18n.i18n("No name")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                    Controls.Label {
                        text: root.keyStore.wording.shortId(root.fingerprint)
                        textFormat: Text.PlainText
                        font: Kirigami.Theme.fixedWidthFont
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
                RowLayout {
                    spacing: Kirigami.Units.largeSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        text: root.key?.email || KI18n.i18n("No email")
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        font: Kirigami.Theme.smallFont
                        color: Kirigami.Theme.disabledTextColor
                    }
                    Controls.Label {
                        text: root.keyStore.wording.keyFacts(root.key?.subkeys?.[0])
                        textFormat: Text.PlainText
                        font: Kirigami.Theme.smallFont
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }
        }
    }
    Controls.Label {
        Layout.fillWidth: true
        text: {
            const use = KI18n.i18n("With this file you can open your backups on another computer.");
            if (root.protection === "passphrase")
                return use + " " + KI18n.i18n("It keeps the passphrase of the key; store it somewhere private.");
            return use + " " + KI18n.i18n("Store it somewhere private.");
        }
        wrapMode: Text.Wrap
    }
    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: root.protection === "nothing"
        type: Kirigami.MessageType.Warning
        text: KI18n.i18n("This key has no passphrase: anyone who gets the file will be able to use it.")
    }
    Controls.CheckBox {
        id: understoodCheck
        Layout.fillWidth: true
        enabled: !root.keyStore.controller.operationBusy
        text: KI18n.i18nc("@option:check", "I understand that I must store this file somewhere private")
    }
}
