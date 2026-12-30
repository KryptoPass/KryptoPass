import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.layershell as LayerShell
import org.kde.plasma.core as PlasmaCore

// What the browser extension shows over a web page. It is KRunner's window: the same
// frame, blur and shadow, floating over every other. It opens under the fields of the
// page or, if their place is unknown, where KRunner does. The site is the one the
// browser reports; the page only decides where its own fields are.
PlasmaCore.Window {
    id: root

    // The question, with its `id` and the place of its `fields`.
    property var request: null
    // Without the keyboard it is only read.
    property bool takesKeyboard: true
    // Going anywhere else means no, unless what was typed here is worth keeping.
    property bool closesOnLeave: true
    // The height it would like, so the side does not change with its content.
    property real fullHeight: contentHeight
    property real contentHeight: mainItem?.implicitHeight ?? 0
    // Without room for this much, it covers part of the fields instead of losing its end.
    property real leastHeight: 0
    property real contentWidth: fieldWidth
    // Under a form is its button; what is only read stays off it.
    property bool prefersAbove: false
    property string layerScope: "kryptopass-page-panel"
    // Whether the keyboard is where it has to be.
    property bool keyboardHere: active
    readonly property bool focused: visible && keyboardHere
    // Only with the keyboard here, and past the keys and clicks meant for the
    // window that was here before.
    property bool ready: false
    property bool hadFocus: false
    // A pointer that was already there chooses nothing until it moves.
    property bool pointerMoved: false

    // Where the fields are, in pixels of the whole desktop; null if unknown.
    readonly property var fields: request?.fields ?? null
    // The screen of the browser, which is the active one.
    readonly property rect area: fields ? Qt.rect(fields.screen.x, fields.screen.y, fields.screen.width, fields.screen.height) : Qt.rect(0, 0, mainItem?.Screen.width ?? 0, mainItem?.Screen.height ?? 0)
    readonly property int gap: Kirigami.Units.smallSpacing
    readonly property real roomBelow: fields ? area.y + area.height - (fields.y + fields.height) - gap * 2 : area.height * 0.7
    readonly property real roomAbove: fields ? fields.y - area.y - gap * 2 : 0
    readonly property bool above: !!fields && (prefersAbove ? roomAbove >= contentHeight + topPadding + bottomPadding : roomBelow < Math.min(fullHeight, Kirigami.Units.gridUnit * 14) && roomAbove > roomBelow)
    readonly property real room: Math.max(above ? roomAbove : roomBelow, Math.min(leastHeight + topPadding + bottomPadding, area.height - gap * 2))
    readonly property real fieldWidth: Math.max(Kirigami.Units.gridUnit * 20, Math.min(fields?.width ?? Kirigami.Units.gridUnit * 26, Kirigami.Units.gridUnit * 30))
    readonly property int left: Math.round(Math.max(area.x + gap, Math.min(fields?.x ?? 0, area.x + area.width - width - gap)))
    readonly property int top: {
        if (!fields)
            return Math.round(area.y + area.height * 0.2);
        const beside = above ? fields.y - gap - height : fields.y + fields.height + gap;
        return Math.round(Math.max(area.y + gap, Math.min(beside, area.y + area.height - gap - height)));
    }

    // The keyboard goes to what has to have it.
    signal opened
    // The user went anywhere else, or closed it.
    signal dismissed

    // Another question, or none. `stays`: it goes on in the window as it is.
    function show(next, stays) {
        ready = false;
        pointerMoved = false;
        if (!stays) {
            visible = false;
            hadFocus = false;
        }
        request = next;
        if (stays)
            readyTimer.restart();
        else if (next)
            open();
    }
    // Hidden before answering, so the keyboard is back in the browser when it fills,
    // and so it fades as it was instead of shrinking to nothing.
    function hideForGood() {
        visible = false;
        request = null;
        ready = false;
    }
    function open() {
        // The previous question may still be giving the keyboard back.
        if (active) {
            openTimer.restart();
            return;
        }
        visible = true;
        opened();
        if (takesKeyboard)
            focusTimer.restart();
    }
    function leave(id) {
        if (id && request?.id === id)
            dismissed();
    }

    // On its own: a window with a parent waits for it, and the main one is
    // usually hidden in the tray.
    transientParent: null
    flags: takesKeyboard ? Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint : Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint | Qt.WindowDoesNotAcceptFocus
    width: Math.round(Math.min(Math.max(fieldWidth, contentWidth), area.width - gap * 2))
    height: Math.round(Math.min(contentHeight + topPadding + bottomPadding, room))

    LayerShell.Window.scope: layerScope
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    // Without a left edge it is centered.
    LayerShell.Window.anchors: fields ? LayerShell.Window.AnchorTop | LayerShell.Window.AnchorLeft : LayerShell.Window.AnchorTop
    LayerShell.Window.margins.left: fields ? left - area.x : 0
    LayerShell.Window.wantsToBeOnActiveScreen: true
    LayerShell.Window.margins.top: top - area.y
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: takesKeyboard ? LayerShell.Window.KeyboardInteractivityOnDemand : LayerShell.Window.KeyboardInteractivityNone

    onFocusedChanged: {
        if (!takesKeyboard)
            return;
        if (focused) {
            hadFocus = true;
            readyTimer.restart();
        } else if (hadFocus && closesOnLeave) {
            Qt.callLater(leave, request?.id);
        }
    }
    onClosing: dismissed()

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
            if (root.visible && !root.hadFocus && root.closesOnLeave) {
                console.warn("page panel dismissed: no keyboard focus");
                root.dismissed();
            }
        }
    }
    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: root.takesKeyboard
        onActivated: root.dismissed()
    }
}
