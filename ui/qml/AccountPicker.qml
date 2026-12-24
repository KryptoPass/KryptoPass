pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.components as Components
import org.kde.ki18n
import org.kde.layershell as LayerShell
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kryptopass.desktop as Backend

// Which account the browser extension fills (Vault.Fill). It is KRunner's window: the
// same frame, blur and shadow, floating over every other. It opens under the fields of
// the page or, if their place is unknown, where KRunner does. The site is the one the
// browser reports; the page only decides where its own fields are.
PlasmaCore.Window {
    id: root

    required property Backend.ShellController shellController
    property var request: null
    readonly property var accounts: request?.accounts ?? []
    readonly property var matches: {
        const words = search.text.toLocaleLowerCase().split(/\s+/).filter(word => word);
        return accounts.filter(account => {
            const text = [account.name, account.address, account.detail, account.title].join(" ").toLocaleLowerCase();
            return words.every(word => text.includes(word));
        });
    }
    // Only with the keyboard here, and past the keys and clicks meant for the
    // window that was here before.
    property bool ready: false
    readonly property bool focused: visible && active && search.activeFocus
    property bool hadFocus: false
    // A pointer that was already there chooses nothing until it moves.
    property bool pointerMoved: false

    // Where the fields are, in pixels of the whole desktop; null if unknown.
    readonly property var fields: request?.fields ?? null
    // The screen of the browser, which is the active one.
    readonly property rect area: fields ? Qt.rect(fields.screen.x, fields.screen.y, fields.screen.width, fields.screen.height) : Qt.rect(0, 0, content.Screen.width, content.Screen.height)
    readonly property int gap: Kirigami.Units.smallSpacing
    readonly property real roomBelow: fields ? area.y + area.height - (fields.y + fields.height) - gap * 2 : area.height * 0.7
    readonly property real roomAbove: fields ? fields.y - area.y - gap * 2 : 0
    // The height it would like, so the side does not change while filtering.
    readonly property real fullHeight: header.implicitHeight + accounts.length * rowHeight + Kirigami.Units.gridUnit * 3
    readonly property bool above: !!fields && roomBelow < Math.min(fullHeight, Kirigami.Units.gridUnit * 14) && roomAbove > roomBelow
    readonly property real room: above ? roomAbove : roomBelow
    readonly property int rowHeight: Math.round(Kirigami.Units.gridUnit * 2.1)
    readonly property int left: Math.round(Math.max(area.x + gap, Math.min(fields?.x ?? 0, area.x + area.width - width - gap)))
    readonly property int top: {
        if (!fields)
            return Math.round(area.y + area.height * 0.2);
        return Math.round(above ? fields.y - gap - height : fields.y + fields.height + gap);
    }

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
        root.pointerMoved = false;
        search.text = "";
        root.request = next;
        if (next)
            root.open();
    }
    function open() {
        // The previous question may still be giving the keyboard back.
        if (root.active) {
            openTimer.restart();
            return;
        }
        root.selectFirst();
        root.visible = true;
        search.forceActiveFocus();
        focusTimer.restart();
    }
    // KryptoPass says whether the first account is likely. While filtering, one of
    // another address is never chosen for the user.
    function selectFirst() {
        const likely = search.text.length > 0 ? root.matches[0]?.exact : root.request?.firstIsLikely;
        list.currentIndex = likely ? 0 : -1;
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
    function dismiss(id) {
        if (id && root.request?.id === id)
            root.answer(-1);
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
    title: KI18n.i18nc("@title:window", "Choose Account")
    width: Math.round(Math.max(Kirigami.Units.gridUnit * 20, Math.min(fields?.width ?? Kirigami.Units.gridUnit * 26, Kirigami.Units.gridUnit * 30)))
    height: Math.round(Math.min(content.implicitHeight + topPadding + bottomPadding, room))

    LayerShell.Window.scope: "kryptopass-account-picker"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    // Without a left edge it is centered.
    LayerShell.Window.anchors: fields ? LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft : LayerShell.Window.AnchorTop
    LayerShell.Window.margins.left: fields ? left - area.x : 0
    LayerShell.Window.wantsToBeOnActiveScreen: true
    LayerShell.Window.margins.top: top - area.y
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

    // Going anywhere else means no.
    onFocusedChanged: {
        if (focused) {
            hadFocus = true;
            readyTimer.restart();
        } else if (hadFocus) {
            Qt.callLater(dismiss, request?.id);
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
        id: openTimer
        interval: 20
        onTriggered: {
            if (root.request)
                root.open();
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

    mainItem: ColumnLayout {
        id: content
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.Window

        HoverHandler {
            property point start
            onHoveredChanged: start = point.scenePosition
            onPointChanged: {
                if (Math.abs(point.scenePosition.x - start.x) + Math.abs(point.scenePosition.y - start.y) > 3)
                    root.pointerMoved = true;
            }
        }

        RowLayout {
            id: header
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                source: "org.kryptopass.desktop"
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: implicitWidth
            }
            Controls.TextField {
                id: search
                Layout.fillWidth: true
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
            }
            // The site stays in view while the field shows what is typed.
            Controls.Label {
                Layout.maximumWidth: root.width / 2
                visible: search.text.length > 0
                text: root.request?.site ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                opacity: 0.6
            }
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: contentHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationWraps: true
            highlightMoveDuration: 0
            highlightResizeDuration: 0
            highlight: PlasmaExtras.Highlight {}
            model: root.matches
            // The view picks its first row by itself when the rows change.
            onModelChanged: root.selectFirst()

            Controls.ScrollIndicator.vertical: Controls.ScrollIndicator {}

            delegate: Controls.ItemDelegate {
                id: row
                required property int index
                required property var modelData

                function point() {
                    if (hovered && root.pointerMoved)
                        list.currentIndex = index;
                }

                width: ListView.view.width
                height: root.rowHeight
                enabled: root.ready
                focusPolicy: Qt.NoFocus
                hoverEnabled: true
                background: null
                topPadding: 0
                bottomPadding: 0
                leftPadding: Kirigami.Units.mediumSpacing
                rightPadding: Kirigami.Units.largeSpacing
                Accessible.name: [modelData.name, modelData.address, modelData.detail].filter(text => text).join(", ")
                onHoveredChanged: point()
                onClicked: root.choose(index)

                Connections {
                    target: root
                    function onPointerMovedChanged() {
                        row.point();
                    }
                }

                // As in KRunner, a line where another kind begins: here, the accounts of
                // another address.
                Kirigami.Separator {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    visible: row.index > 0 && !row.modelData.exact && !!root.matches[row.index - 1]?.exact
                    opacity: 0.5
                }

                contentItem: RowLayout {
                    spacing: Kirigami.Units.largeSpacing

                    Components.Avatar {
                        name: row.modelData.name
                        implicitWidth: Kirigami.Units.iconSizes.medium - Kirigami.Units.smallSpacing
                        implicitHeight: implicitWidth
                        Accessible.ignored: true
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: row.modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        color: Kirigami.Theme.textColor
                    }
                    Controls.Label {
                        Layout.maximumWidth: row.width * 0.6
                        horizontalAlignment: Text.AlignRight
                        visible: text.length > 0
                        text: [row.modelData.address, row.modelData.detail].filter(text => text).join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideMiddle
                        opacity: 0.6
                        color: Kirigami.Theme.textColor
                    }
                }
            }
        }
        Controls.Label {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            visible: root.matches.length === 0
            horizontalAlignment: Text.AlignHCenter
            opacity: 0.6
            text: KI18n.i18nc("@info", "No matches")
        }
    }
}
