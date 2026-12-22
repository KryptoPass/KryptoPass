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
    readonly property string currentId: current?.id ?? ""
    readonly property bool secret: current?.kind === "secret"
    readonly property string programPath: current?.program ?? ""
    readonly property string programName: current?.program_name || programPath
    readonly property bool ownProgram: !!current?.program_own
    readonly property bool offersAll: secret && !!current?.all_entries
    readonly property bool prefersAll: offersAll && !!current?.prefer_all
    // The answer that Enter gives: allow for our own programs, which the user has
    // just used, and deny for any other.
    readonly property string mainAnswer: {
        if (!ownProgram)
            return "deny";
        if (!secret)
            return "reader";
        return prefersAll ? "program" : "item";
    }
    // Ignores the Enter that started the request and clicks meant for the
    // window that was here before.
    property bool ready: false
    readonly property string question: {
        const item = root.current?.item ?? "";
        if (!root.secret)
            return KI18n.i18nc("@info", "Search the vault");
        switch (root.current?.field) {
        case "username":
            return KI18n.i18nc("@info %1 item title", "Copy the username of “%1”", item);
        case "totp":
            return KI18n.i18nc("@info %1 item title", "Copy the verification code of “%1”", item);
        }
        return KI18n.i18nc("@info %1 item title", "Copy the password of “%1”", item);
    }

    function refresh() {
        try {
            root.pending = JSON.parse(root.shellController.busApprovals());
        } catch (error) {
            root.pending = [];
        }
    }
    function answer(choice) {
        if (!root.current || (choice !== "deny" && !root.ready))
            return;
        root.ready = false;
        root.shellController.answerBusApproval(root.current.id, choice);
        root.refresh();
    }
    function prepare() {
        root.ready = false;
        if (!root.visible || root.currentId.length === 0)
            return;
        readyTimer.restart();
        const buttons = [denyButton, allButton, entryButton, readerButton];
        buttons.find(button => button.choice === root.mainAnswer)?.forceActiveFocus();
    }

    component AnswerButton: Controls.Button {
        id: answerButton

        required property string choice

        function activate(event) {
            event.accepted = true;
            // A key held down since before must not answer.
            if (!event.isAutoRepeat && root.ready)
                clicked();
        }

        // The accent marks only the recommended permission. Everything else is
        // neutral, and denying is never shown as a danger.
        readonly property bool recommended: choice === root.mainAnswer && choice !== "deny"
        readonly property color fill: recommended ? Kirigami.Theme.highlightColor : Kirigami.Theme.backgroundColor
        readonly property color ink: recommended ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor

        Kirigami.Theme.colorSet: Kirigami.Theme.Button
        Kirigami.Theme.inherit: false
        leftPadding: Kirigami.Units.largeSpacing
        rightPadding: Kirigami.Units.largeSpacing
        topPadding: Kirigami.Units.mediumSpacing
        bottomPadding: Kirigami.Units.mediumSpacing
        Accessible.name: text
        contentItem: Controls.Label {
            text: answerButton.Kirigami.MnemonicData.richTextLabel
            textFormat: Text.StyledText
            color: answerButton.ink
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.ColorUtils.linearInterpolation(answerButton.fill, answerButton.ink, answerButton.down ? 0.2 : answerButton.hovered ? 0.1 : 0)
            border.width: answerButton.activeFocus ? 2 : 1
            border.color: answerButton.activeFocus && !answerButton.recommended ? Kirigami.Theme.focusColor : Kirigami.ColorUtils.linearInterpolation(answerButton.fill, answerButton.ink, answerButton.activeFocus ? 0.6 : 0.25)
        }
        onClicked: root.answer(choice)
        Keys.onReturnPressed: event => activate(event)
        Keys.onEnterPressed: event => activate(event)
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

    onCurrentIdChanged: Qt.callLater(prepare)
    onActiveChanged: {
        if (active)
            prepare();
    }
    onVisibleChanged: {
        if (!visible)
            return;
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

    Timer {
        id: readyTimer
        interval: 500
        onTriggered: root.ready = true
    }
    Shortcut {
        sequences: [StandardKey.Cancel]
        onActivated: root.answer("deny")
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
                Layout.alignment: Qt.AlignTop
                source: root.secret ? "dialog-password" : "system-search"
                implicitWidth: Kirigami.Units.iconSizes.medium
                implicitHeight: Kirigami.Units.iconSizes.medium
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: root.question
                }
                Controls.Label {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: root.secret ? KI18n.i18nc("@info %1 program", "%1 · until you lock the vault", root.programName) : KI18n.i18nc("@info %1 program", "%1 · always allowed from now on", root.programName)
                }
                // Another program's path helps to decide; ours is already known.
                Controls.Label {
                    Layout.fillWidth: true
                    visible: !root.ownProgram && root.programPath.length > 0
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    color: Kirigami.Theme.disabledTextColor
                    font: Kirigami.Theme.smallFont
                    text: root.programPath
                }
                Controls.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.disabledTextColor
                    font: Kirigami.Theme.smallFont
                    text: root.secret ? KI18n.i18nc("@info", "Allowing an item includes its password, username and verification code.") : KI18n.i18nc("@info", "Titles, usernames, sites and folders; never passwords.")
                }
            }
        }

        Controls.Label {
            Layout.fillWidth: true
            visible: root.pending.length > 1
            color: Kirigami.Theme.disabledTextColor
            font: Kirigami.Theme.smallFont
            text: KI18n.i18ncp("@info", "%1 more request waiting", "%1 more requests waiting", root.pending.length - 1)
        }

        // Deny stays apart on the left. The recommended permission is always in
        // the right corner; for a program that is not ours, the narrowest one.
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            AnswerButton {
                id: denyButton
                choice: "deny"
                text: KI18n.i18nc("@action:button", "Deny")
            }
            Item {
                Layout.fillWidth: true
            }
            RowLayout {
                spacing: Kirigami.Units.smallSpacing
                layoutDirection: root.prefersAll ? Qt.RightToLeft : Qt.LeftToRight

                AnswerButton {
                    id: allButton
                    visible: root.offersAll
                    choice: "program"
                    text: KI18n.i18nc("@action:button", "Allow All Items")
                }
                AnswerButton {
                    id: entryButton
                    visible: root.secret
                    choice: "item"
                    text: KI18n.i18nc("@action:button", "Allow This Item")
                }
                AnswerButton {
                    id: readerButton
                    visible: !!root.current && !root.secret
                    choice: "reader"
                    text: KI18n.i18nc("@action:button", "Allow")
                }
            }
        }
    }
}
