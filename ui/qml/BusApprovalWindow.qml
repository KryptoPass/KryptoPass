pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// Answers what another program asks of org.kryptopass.Vault (docs/plan-api-dbus.md):
// searching the vault, or one secret. A top-level window, so it appears while
// the main window is hidden in the tray. Only this window can answer.
Controls.ApplicationWindow {
    id: root

    required property Backend.ShellController shellController
    property var pending: []
    readonly property var current: pending.length > 0 ? pending[0] : null
    readonly property bool secret: current?.kind === "secret"
    readonly property string programName: {
        const path = current?.program ?? "";
        return path.substring(path.lastIndexOf("/") + 1);
    }
    readonly property string fieldLabel: {
        switch (current?.field) {
        case "password":
            return KI18n.i18nc("@item requested field", "password");
        case "username":
            return KI18n.i18nc("@item requested field", "username");
        case "totp":
            return KI18n.i18nc("@item requested field", "verification code");
        }
        return current?.field ?? "";
    }

    function refresh() {
        try {
            root.pending = JSON.parse(root.shellController.busApprovals());
        } catch (error) {
            root.pending = [];
        }
    }
    function answer(choice) {
        if (root.current)
            root.shellController.answerBusApproval(root.current.id, choice);
        root.refresh();
    }

    transientParent: null
    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowCloseButtonHint | Qt.WindowStaysOnTopHint
    modality: Qt.NonModal
    title: KI18n.i18nc("@title:window", "Access to the Vault")
    width: Kirigami.Units.gridUnit * 26
    height: content.implicitHeight + Kirigami.Units.largeSpacing * 2
    minimumWidth: Kirigami.Units.gridUnit * 22
    x: screen.virtualX + Math.round((screen.width - width) / 2)
    y: screen.virtualY + Math.round((screen.height - height) / 2)
    visible: !!current

    onVisibleChanged: {
        if (visible)
            Qt.callLater(function () {
                root.raise();
                root.requestActivate();
            });
    }
    // Closing the window refuses the request it shows.
    onClosing: function (event) {
        event.accepted = false;
        root.answer("deny");
    }

    ColumnLayout {
        id: content
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: root.secret ? "dialog-password" : "system-search"
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
                Layout.alignment: Qt.AlignTop
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    wrapMode: Text.Wrap
                    text: root.secret ? KI18n.i18nc("@info %1 program, %2 field, %3 item title", "%1 wants the %2 of “%3”", root.programName, root.fieldLabel, root.current?.item ?? "") : KI18n.i18nc("@info %1 program", "%1 wants to search the vault", root.programName)
                }
                Controls.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.WrapAnywhere
                    opacity: 0.7
                    font: Kirigami.Theme.smallFont
                    text: root.current?.program ?? ""
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: !root.secret
                    wrapMode: Text.Wrap
                    text: KI18n.i18nc("@info", "Titles, usernames, sites and folders; never passwords.")
                }
                Controls.Label {
                    visible: root.pending.length > 1
                    opacity: 0.7
                    text: KI18n.i18ncp("@info", "%1 more request waiting", "%1 more requests waiting", root.pending.length - 1)
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignRight
            layoutDirection: Qt.RightToLeft
            spacing: Kirigami.Units.smallSpacing

            Controls.Button {
                visible: !root.secret
                icon.name: "dialog-ok"
                text: KI18n.i18nc("@action:button", "Allow")
                onClicked: root.answer("reader")
            }
            Controls.Button {
                visible: root.secret
                icon.name: "dialog-ok"
                text: KI18n.i18nc("@action:button", "Only This Item")
                onClicked: root.answer("item")
            }
            Controls.Button {
                visible: root.secret
                text: KI18n.i18nc("@action:button", "This Program Until Locked")
                onClicked: root.answer("program")
            }
            Controls.Button {
                icon.name: "dialog-cancel"
                text: KI18n.i18nc("@action:button", "Deny")
                onClicked: root.answer("deny")
            }
        }
    }
}
