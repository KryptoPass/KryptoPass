pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kde.layershell as LayerShell
import org.kryptopass.desktop as Backend

// Which account the browser extension fills (Vault.Fill), floating over every window
// like KRunner. The site is the one the browser reports; nothing here comes from the page.
Window {
    id: root

    required property Backend.ShellController shellController
    property var request: null
    readonly property var accounts: request?.accounts ?? []
    readonly property var matches: {
        const words = search.text.toLocaleLowerCase().split(/\s+/).filter(word => word);
        return accounts.filter(account => {
            const text = [account.name, account.detail, account.title].join(" ").toLocaleLowerCase();
            return words.every(word => text.includes(word));
        });
    }
    // Only with the keyboard here, and past the keys and clicks meant for the
    // window that was here before.
    property bool ready: false
    readonly property bool focused: visible && active && search.activeFocus
    property bool hadFocus: false
    readonly property int shadow: Kirigami.Units.gridUnit

    function refresh() {
        let next = null;
        try {
            next = JSON.parse(root.shellController.fillChoice());
        } catch (error) {
            next = null;
        }
        if (next?.id === root.request?.id)
            return;
        root.visible = false;
        root.ready = false;
        root.hadFocus = false;
        root.request = next;
        search.text = "";
        if (!next)
            return;
        root.selectFirst();
        root.visible = true;
        search.forceActiveFocus();
        focusTimer.restart();
    }
    // Another host of the same domain is never chosen for the user.
    function selectFirst() {
        list.currentIndex = root.matches[0]?.exact ? 0 : -1;
        list.positionViewAtBeginning();
    }
    function answer(position) {
        const id = root.request?.id;
        if (!id)
            return;
        // Hidden first, so the keyboard is back in the browser when it fills.
        root.request = null;
        root.visible = false;
        root.ready = false;
        search.text = "";
        root.shellController.answerFillChoice(id, position);
    }
    function choose(index) {
        const account = root.matches[index];
        if (root.ready && account)
            root.answer(account.position);
    }

    // On its own: a window with a parent waits for it, and the main one is
    // usually hidden in the tray.
    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"
    title: KI18n.i18nc("@title:window", "Choose Account")
    width: Kirigami.Units.gridUnit * 24 + shadow * 2
    height: panel.implicitHeight + shadow * 2
    x: screen.virtualX + Math.round((screen.width - width) / 2)
    y: screen.virtualY + Math.round(screen.height * 0.2)

    LayerShell.Window.scope: "kryptopass-account-picker"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
    LayerShell.Window.margins.top: Math.round(screen.height * 0.2)
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.wantsToBeOnActiveScreen: true
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

    // Going anywhere else means no.
    onFocusedChanged: {
        if (focused) {
            hadFocus = true;
            readyTimer.restart();
        } else if (hadFocus) {
            answer(-1);
        }
    }
    onClosing: answer(-1)

    Connections {
        target: root.shellController
        function onBusActionRequested(action) {
            if (action === "fillChoiceChanged")
                root.refresh();
        }
    }
    Timer {
        id: readyTimer
        interval: 200
        onTriggered: root.ready = root.focused
    }
    // What is typed must never land in the page: without the keyboard, no question.
    Timer {
        id: focusTimer
        interval: 500
        onTriggered: {
            if (root.visible && !root.hadFocus) {
                console.warn("account picker dismissed: no keyboard focus");
                root.answer(-1);
            }
        }
    }
    Shortcut {
        sequences: [StandardKey.Cancel]
        onActivated: root.answer(-1)
    }
    TapHandler {
        onTapped: eventPoint => {
            if (!panel.contains(panel.mapFromItem(null, eventPoint.position)))
                root.answer(-1);
        }
    }

    Kirigami.ShadowedRectangle {
        id: panel
        anchors.fill: parent
        anchors.margins: root.shadow
        implicitHeight: content.implicitHeight
        radius: Kirigami.Units.cornerRadius * 2
        color: Kirigami.Theme.backgroundColor
        border.width: 1
        border.color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, Kirigami.Theme.frameContrast)
        shadow.size: root.shadow
        shadow.yOffset: 2
        shadow.color: Qt.rgba(0, 0, 0, 0.45)

        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.View

        ColumnLayout {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: 0

            Controls.TextField {
                id: search
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                leftPadding: Kirigami.Units.iconSizes.smallMedium + Kirigami.Units.largeSpacing * 2
                rightPadding: site.visible ? site.width + Kirigami.Units.largeSpacing * 2 : Kirigami.Units.largeSpacing
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                placeholderText: root.request?.site ?? ""
                Accessible.name: KI18n.i18nc("@label:textbox %1 is a web site", "Filter the accounts for %1", root.request?.site ?? "")
                background: null

                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onPressed: event => {
                    if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
                        return;
                    event.accepted = true;
                    if (!event.isAutoRepeat)
                        root.choose(list.currentIndex);
                }

                Kirigami.Icon {
                    anchors.left: parent.left
                    anchors.leftMargin: Kirigami.Units.largeSpacing
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: Kirigami.Units.iconSizes.smallMedium
                    implicitHeight: implicitWidth
                    source: "org.kryptopass.desktop"
                }
                // The site stays in view while the field shows what is typed.
                Controls.Label {
                    id: site
                    anchors.right: parent.right
                    anchors.rightMargin: Kirigami.Units.largeSpacing
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, parent.width / 2)
                    visible: search.text.length > 0
                    text: root.request?.site ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: Kirigami.Theme.disabledTextColor
                }
            }
            Kirigami.Separator {
                Layout.fillWidth: true
            }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(contentHeight + topMargin + bottomMargin, Kirigami.Units.gridUnit * 24)
                topMargin: Kirigami.Units.smallSpacing
                bottomMargin: Kirigami.Units.smallSpacing
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                highlightMoveDuration: 0
                model: root.matches
                // The view picks its first row by itself when the rows change.
                onModelChanged: root.selectFirst()
                Controls.ScrollBar.vertical: Controls.ScrollBar {}

                delegate: Controls.ItemDelegate {
                    id: row
                    required property int index
                    required property var modelData

                    width: ListView.view.width
                    leftInset: Kirigami.Units.smallSpacing
                    rightInset: Kirigami.Units.smallSpacing
                    leftPadding: Kirigami.Units.largeSpacing * 2
                    rightPadding: Kirigami.Units.largeSpacing * 2
                    topPadding: Kirigami.Units.mediumSpacing
                    bottomPadding: Kirigami.Units.mediumSpacing
                    enabled: root.ready
                    focusPolicy: Qt.NoFocus
                    highlighted: ListView.isCurrentItem
                    Accessible.name: [modelData.name, modelData.detail].filter(text => text).join(", ")
                    onClicked: root.choose(index)

                    contentItem: ColumnLayout {
                        spacing: 0

                        Controls.Label {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                            color: row.highlighted ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: row.modelData.detail
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                            opacity: 0.7
                            font: Kirigami.Theme.smallFont
                            color: row.highlighted ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        }
                    }
                    background: Rectangle {
                        radius: Kirigami.Units.cornerRadius
                        color: row.highlighted ? Kirigami.Theme.highlightColor : row.hovered ? Qt.alpha(Kirigami.Theme.highlightColor, 0.2) : "transparent"
                    }
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                visible: root.matches.length === 0
                horizontalAlignment: Text.AlignHCenter
                color: Kirigami.Theme.disabledTextColor
                text: KI18n.i18nc("@info", "No matches")
            }
        }
    }
}
