pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import QtQuick.Templates as Templates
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
    // Looking in the whole vault instead of in this site's accounts.
    property bool everywhere: false
    property var found: []
    // The only account, of another site, when all there is to do is to confirm it.
    readonly property var confirming: request?.confirm ? accounts[0] : null
    readonly property string site: request?.site ?? ""
    readonly property var matches: {
        if (confirming)
            return [];
        if (everywhere)
            return found;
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
    readonly property real fullHeight: header.implicitHeight + Math.min(maxRows, everywhere ? maxRows : Math.max(accounts.length, 1)) * rowHeight + Kirigami.Units.gridUnit * 3
    readonly property bool above: !!fields && roomBelow < Math.min(fullHeight, Kirigami.Units.gridUnit * 14) && roomAbove > roomBelow
    readonly property real room: above ? roomAbove : roomBelow
    readonly property real fieldWidth: Math.max(Kirigami.Units.gridUnit * 20, Math.min(fields?.width ?? Kirigami.Units.gridUnit * 26, Kirigami.Units.gridUnit * 30))
    // The field's width, and a little more if an account does not fit in it.
    readonly property real contentWidth: {
        const widest = Math.max(0, ...accounts.map(account => metrics.advanceWidth(account.name) + metrics.advanceWidth(root.detailOf(account))));
        return Math.min(widest + Kirigami.Units.iconSizes.medium + Kirigami.Units.gridUnit * 4, fieldWidth + Kirigami.Units.gridUnit * 5);
    }
    // The rest scrolls.
    readonly property int maxRows: 8
    readonly property int rowHeight: Math.round(Kirigami.Units.gridUnit * 2.1)
    readonly property int left: Math.round(Math.max(area.x + gap, Math.min(fields?.x ?? 0, area.x + area.width - width - gap)))
    readonly property int top: {
        if (!fields)
            return Math.round(area.y + area.height * 0.2);
        return Math.round(above ? fields.y - gap - height : fields.y + fields.height + gap);
    }

    function detailOf(account) {
        return [account.address, account.detail].filter(text => text).join(" · ");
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
        // Confirming goes on in the same window.
        const stays = !!next?.confirm && root.focused;
        root.ready = false;
        root.pointerMoved = false;
        if (!stays) {
            root.visible = false;
            root.hadFocus = false;
        }
        root.request = next;
        root.setEverywhere(false);
        search.text = "";
        if (stays)
            readyTimer.restart();
        else if (next)
            root.open();
    }
    function setEverywhere(on) {
        root.everywhere = on;
        root.found = [];
        if (on)
            searchTimer.restart();
        root.selectFirst();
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
        // Whatever is found in the whole vault asks to confirm afterwards.
        const likely = everywhere ? root.found.length > 0 : search.text.length > 0 ? root.matches[0]?.exact : root.request?.firstIsLikely;
        list.currentIndex = likely ? 0 : -1;
        list.positionViewAtBeginning();
    }
    function answer(position) {
        const id = root.request?.id;
        if (!id)
            return;
        // Hidden first, so the keyboard is back in the browser when it fills, and so
        // it fades as it was instead of shrinking to nothing.
        root.visible = false;
        root.request = null;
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
        if (!root.ready)
            return;
        if (confirming)
            root.answer(0);
        else if (account && everywhere)
            root.shellController.answerFillOther(root.request.id, account.id);
        else if (account)
            root.answer(account.position);
        else if (accounts.length === 0 && !everywhere)
            root.setEverywhere(true);
    }

    // On its own: a window with a parent waits for it, and the main one is
    // usually hidden in the tray.
    transientParent: null
    flags: Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    title: KI18n.i18nc("@title:window", "Choose Account")
    width: Math.round(Math.min(Math.max(fieldWidth, contentWidth), area.width - gap * 2))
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

    FontMetrics {
        id: metrics
        font: Kirigami.Theme.defaultFont
    }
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
        id: searchTimer
        interval: 60
        onTriggered: root.found = root.everywhere ? JSON.parse(root.shellController.searchFillAccounts(search.text)) : []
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
    Shortcut {
        sequences: ["Alt+F"]
        enabled: root.ready && !root.confirming
        onActivated: root.setEverywhere(!root.everywhere)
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
                readOnly: !!root.confirming
                placeholderText: root.everywhere ? KI18n.i18nc("@info:placeholder", "Search the whole vault") : root.site
                Accessible.name: root.everywhere ? placeholderText : KI18n.i18nc("@label:textbox %1 is a web site", "Filter the accounts for %1", root.site)
                background: null

                onTextChanged: {
                    if (root.everywhere)
                        searchTimer.restart();
                }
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
                visible: search.text.length > 0 || root.everywhere
                text: root.site
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                opacity: 0.6
            }
        }
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: Math.min(contentHeight, root.maxRows * root.rowHeight)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            keyNavigationWraps: true
            highlightMoveDuration: 0
            highlightResizeDuration: 0
            highlight: PlasmaExtras.Highlight {}
            model: root.matches
            // The view picks its first row by itself when the rows change.
            onModelChanged: root.selectFirst()

            // Thin and over the margin, and always there when something is out of view.
            // Without the desktop style, which draws a whole column.
            Controls.ScrollBar.vertical: Templates.ScrollBar {
                id: bar
                visible: size < 1
                hoverEnabled: true
                minimumSize: 0.1
                implicitWidth: Kirigami.Units.smallSpacing * 2
                padding: 1
                contentItem: Rectangle {
                    implicitWidth: Kirigami.Units.smallSpacing
                    radius: width / 2
                    color: Kirigami.Theme.textColor
                    opacity: bar.pressed ? 0.6 : bar.hovered ? 0.45 : 0.25
                }
            }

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
                rightPadding: bar.visible ? Kirigami.Units.largeSpacing + Kirigami.Units.smallSpacing : Kirigami.Units.largeSpacing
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
                        text: root.detailOf(row.modelData)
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
            visible: root.matches.length === 0 && !root.confirming && (search.text.length > 0 || !root.everywhere)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            opacity: 0.6
            text: root.accounts.length === 0 && !root.everywhere ? KI18n.i18nc("@info %1 is a web site", "No accounts for %1", root.site) : KI18n.i18nc("@info", "No matches")
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            visible: !!root.confirming
            spacing: Kirigami.Units.largeSpacing

            Controls.Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.bold: true
                text: root.confirming?.name ?? ""
            }
            Controls.Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                text: root.confirming?.address ? KI18n.i18nc("@info %1 and %2 are web sites", "This account is from %1. Fill it in %2?", root.confirming.address, root.site) : KI18n.i18nc("@info %1 is a web site", "This account has no address. Fill it in %1?", root.site)
            }
            RowLayout {
                Layout.fillWidth: true

                Controls.Button {
                    focusPolicy: Qt.NoFocus
                    text: KI18n.i18nc("@action:button", "Cancel")
                    onClicked: root.answer(-1)
                }
                Item {
                    Layout.fillWidth: true
                }
                Controls.Button {
                    focusPolicy: Qt.NoFocus
                    enabled: root.ready
                    text: KI18n.i18nc("@action:button", "Fill")
                    onClicked: root.choose(0)
                }
            }
        }
        Kirigami.Separator {
            Layout.fillWidth: true
            visible: footer.visible
            opacity: 0.5
        }
        Controls.ItemDelegate {
            id: footer
            Layout.fillWidth: true
            visible: !root.confirming
            enabled: root.ready
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            leftPadding: Kirigami.Units.mediumSpacing
            rightPadding: Kirigami.Units.largeSpacing
            topPadding: Kirigami.Units.smallSpacing
            bottomPadding: Kirigami.Units.smallSpacing
            text: root.everywhere ? KI18n.i18nc("@action:button %1 is a web site", "Only Accounts for %1", root.site) : KI18n.i18nc("@action:button", "Search the Whole Vault")
            background: null
            onClicked: root.setEverywhere(!root.everywhere)

            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                opacity: footer.hovered ? 1 : 0.7

                Kirigami.Icon {
                    source: root.everywhere ? "view-filter" : "search"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: footer.text
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                }
                Controls.Label {
                    text: "Alt+F"
                    opacity: 0.7
                }
            }
        }
    }
}
