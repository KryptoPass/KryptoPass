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
    property bool allowAllEntry: false
    readonly property var current: pending.length > 0 ? pending[0] : null
    readonly property bool secret: current?.kind === "secret"
    readonly property string programPath: current?.program ?? ""
    readonly property string programName: current?.program_name || programPath
    readonly property bool ownProgram: !!current?.program_own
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
    width: Kirigami.Units.gridUnit * 30
    height: content.implicitHeight + Kirigami.Units.largeSpacing * 2
    minimumWidth: Kirigami.Units.gridUnit * 24
    x: screen.virtualX + Math.round((screen.width - width) / 2)
    y: screen.virtualY + Math.round((screen.height - height) / 2)
    visible: !!current

    onCurrentChanged: allowAllEntry = false
    onVisibleChanged: {
        if (!visible) {
            allowAllEntry = false;
            return;
        }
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

            Rectangle {
                Layout.preferredWidth: Kirigami.Units.iconSizes.large
                Layout.preferredHeight: Kirigami.Units.iconSizes.large
                Layout.alignment: Qt.AlignTop
                radius: width / 2
                color: Kirigami.Theme.alternateBackgroundColor
                border.width: 1
                border.color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.18)

                Kirigami.Icon {
                    anchors.centerIn: parent
                    source: root.secret ? "dialog-password" : "system-search"
                    implicitWidth: Kirigami.Units.iconSizes.smallMedium
                    implicitHeight: Kirigami.Units.iconSizes.smallMedium
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: root.secret ? KI18n.i18nc("@info %1 program, %2 field, %3 item title", "%1 wants to copy the %2 of “%3”", root.programName, root.fieldLabel, root.current?.item ?? "") : KI18n.i18nc("@info %1 program", "%1 wants to search the vault", root.programName)
                }

                Controls.Label {
                    Layout.fillWidth: true
                    visible: !root.secret
                    wrapMode: Text.Wrap
                    opacity: 0.75
                    text: KI18n.i18nc("@info", "Titles, usernames, sites and folders; never passwords.")
                }

                Controls.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    opacity: 0.65
                    font: Kirigami.Theme.smallFont
                    text: root.secret ? KI18n.i18nc("@info", "Permissions are temporary and forgotten when you lock the vault.") : KI18n.i18nc("@info", "This permission is remembered for this program.")
                }

                Controls.Label {
                    Layout.fillWidth: true
                    visible: !root.ownProgram && root.programPath.length > 0
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    opacity: 0.55
                    font: Kirigami.Theme.smallFont
                    text: root.programPath
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: root.secret
            implicitHeight: switchLayout.implicitHeight + Kirigami.Units.largeSpacing * 2
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.Theme.alternateBackgroundColor
            border.width: 1
            border.color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.18)

            RowLayout {
                id: switchLayout
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Controls.Label {
                        Layout.fillWidth: true
                        text: KI18n.i18nc("@option:check", "Allow all entries")
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: KI18n.i18nc("@info %1 item title", "Temporary until the vault locks. Leave it off to allow only “%1”.", root.current?.item ?? "")
                        wrapMode: Text.Wrap
                        opacity: 0.7
                        font: Kirigami.Theme.smallFont
                    }
                }

                Controls.Switch {
                    id: allowAllSwitch
                    onToggled: root.allowAllEntry = checked
                    Accessible.name: KI18n.i18nc("@option:check", "Allow all entries")
                }
                Binding {
                    target: allowAllSwitch
                    property: "checked"
                    value: root.allowAllEntry
                }
            }
        }

        Controls.Label {
            Layout.fillWidth: true
            visible: root.pending.length > 1
            opacity: 0.65
            font: Kirigami.Theme.smallFont
            text: KI18n.i18ncp("@info", "%1 more request waiting", "%1 more requests waiting", root.pending.length - 1)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Controls.Button {
                icon.name: "dialog-cancel"
                text: KI18n.i18nc("@action:button", "Reject")
                onClicked: root.answer("deny")
            }
            Item {
                Layout.fillWidth: true
            }
            Controls.Button {
                icon.name: "dialog-ok"
                highlighted: true
                text: KI18n.i18nc("@action:button", "Confirm")
                onClicked: {
                    if (!root.secret)
                        root.answer("reader");
                    else
                        root.answer(root.allowAllEntry ? "program" : "item");
                }
            }
        }
    }
}
