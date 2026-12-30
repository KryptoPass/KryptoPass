pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop
import org.kryptopass.desktop as Backend

// The passwords that were generated here and used. One that never reached the vault stays
// until the user saves or deletes it.
Controls.ApplicationWindow {
    id: root
    objectName: "passwordHistoryWindow"

    required property SecretStore storeAdapter
    required property Backend.SensitiveClipboard clipboard
    readonly property bool opened: visible
    readonly property var entries: JSON.parse(backend.entriesJson || "[]")
    readonly property int unsavedCount: entries.filter(entry => entry.state === "unsaved").length
    property var shown: []
    /// The row that is open.
    property string currentId: ""
    readonly property var current: shown.find(entry => entry.id === currentId) || null
    property bool revealed: false
    /// Saved from here. The list of the vault may take a while to have them.
    property var savedItems: []

    /// The vault changed: `item` has one of them now.
    signal savedTo(string item)
    signal openRequested(string item)
    /// It has no website to be saved with: the user names its item.
    signal createRequested(string password)

    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowCloseButtonHint
    modality: Qt.WindowModal
    width: Kirigami.Units.gridUnit * 27
    height: Kirigami.Units.gridUnit * 30
    minimumWidth: Kirigami.Units.gridUnit * 22
    minimumHeight: Kirigami.Units.gridUnit * 18
    title: KI18n.i18nc("@title:window", "Generated Passwords")

    function openHistory(onlyUnsaved: bool) {
        search.text = "";
        unsavedChip.checked = onlyUnsaved;
        backend.load();
        if (!visible) {
            x = screen.virtualX + Math.round((screen.width - width) / 2);
            y = screen.virtualY + Math.round((screen.height - height) / 2);
        }
        show();
        raise();
        requestActivate();
        search.forceActiveFocus();
    }
    function itemOf(entry): var {
        return entry?.item ? storeAdapter.entries.find(item => item.id === entry.item) || null : null;
    }
    function inVault(entry): bool {
        return entry?.state === "saved" && (!!itemOf(entry) || savedItems.includes(entry.item));
    }
    function titleOf(entry): string {
        return entry.address || itemOf(entry)?.title || KI18n.i18nc("@label a password that is not for a website", "From the generator");
    }
    /// Keeps the place in the list.
    function refresh() {
        const needle = search.text.trim().toLocaleLowerCase();
        const place = list.contentY;
        shown = entries.filter(entry => {
            if (unsavedChip.checked && entry.state !== "unsaved")
                return false;
            return !needle || [entry.address, entry.user, itemOf(entry)?.title || ""].some(text => text.toLocaleLowerCase().includes(needle));
        }).map(entry => Object.assign({
                day: storeAdapter.dayOf(entry.created)
            }, entry));
        if (!shown.some(entry => entry.id === currentId))
            currentId = "";
        list.currentIndex = shown.findIndex(entry => entry.id === currentId);
        list.forceLayout();
        list.contentY = Math.max(list.originY, Math.min(place, list.originY + list.contentHeight - list.height));
    }
    function choose(index: int) {
        const id = shown[index]?.id || "";
        revealed = false;
        currentId = id === currentId ? "" : id;
        list.currentIndex = currentId ? index : -1;
    }
    function step(by: int) {
        const next = Math.max(0, Math.min(shown.length - 1, list.currentIndex + by));
        if (shown.length > 0 && next !== list.currentIndex)
            choose(next);
        list.positionViewAtIndex(next, ListView.Contain);
    }
    function copy() {
        if (current && clipboard.copySensitive(backend.secret(currentId)))
            toast.show(KI18n.i18n("Copied to clipboard"), "success");
    }
    function save() {
        if (!current || backend.busy || inVault(current))
            return;
        if (current.address || itemOf(current)) {
            backend.save(currentId, false);
            return;
        }
        const password = backend.secret(currentId);
        close();
        createRequested(password);
    }
    function askRemove() {
        if (!current || backend.busy)
            return;
        if (inVault(current))
            backend.remove(currentId);
        else
            removeDialog.open();
    }

    onEntriesChanged: refresh()
    onCurrentIdChanged: revealed = false
    onVisibleChanged: {
        if (!visible) {
            removeDialog.close();
            replaceDialog.close();
            toast.close();
            currentId = "";
            backend.clear();
        }
    }

    Backend.PasswordHistoryController {
        id: backend
        onSaved: item => {
            root.savedItems = root.savedItems.concat(item);
            root.savedTo(item);
            if (root.visible)
                toast.show(KI18n.i18n("Password saved in the vault."), "success");
        }
        onReplaceAsked: (id, title) => {
            replaceDialog.entryId = id;
            replaceDialog.itemTitle = title;
            replaceDialog.open();
        }
        onFailed: message => toast.show(message, "error")
    }
    ToastHost {
        id: toast
        overlayItem: root.Controls.Overlay.overlay
    }
    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: !removeDialog.visible && !replaceDialog.visible
        onActivated: root.close()
    }

    header: PanelHeader {
        headerHeight: Kirigami.Units.gridUnit * 2.5
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            Kirigami.SearchField {
                id: search
                Layout.fillWidth: true
                placeholderText: KI18n.i18nc("@info:placeholder", "Search by website or user")
                onTextChanged: root.refresh()
                Keys.onDownPressed: root.step(1)
                Keys.onUpPressed: root.step(-1)
            }
            Kirigami.Chip {
                id: unsavedChip
                visible: root.unsavedCount > 0 || checked
                text: KI18n.i18nc("@option:check passwords that are not in the vault, %1 is how many", "Unsaved: %1", root.unsavedCount)
                closable: false
                onToggled: root.refresh()
            }
        }
    }

    Controls.ScrollView {
        anchors.fill: parent
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.View
        background: Rectangle {
            color: Kirigami.Theme.backgroundColor
        }

        AppListView {
            id: list
            model: root.shown
            currentIndex: -1
            clip: true
            activeFocusOnTab: true
            section.property: "day"
            section.delegate: Kirigami.ListSectionHeader {
                required property string section
                width: list.width
                text: root.storeAdapter.dayTitle(section)
            }
            Keys.onDownPressed: root.step(1)
            Keys.onUpPressed: root.step(-1)
            Keys.onDeletePressed: root.askRemove()
            Keys.onPressed: event => {
                if (event.matches(StandardKey.Copy)) {
                    root.copy();
                    event.accepted = true;
                }
            }
            delegate: Controls.AbstractButton {
                id: row
                required property var modelData
                required property int index
                readonly property bool open: root.currentId === modelData.id
                readonly property bool stored: root.inVault(modelData)

                width: list.width
                padding: Kirigami.Units.largeSpacing
                Accessible.name: title.text + ", " + detail.text + ", " + standing.text
                onClicked: {
                    list.forceActiveFocus();
                    root.choose(index);
                }
                background: Rectangle {
                    color: Qt.alpha(Kirigami.Theme.highlightColor, row.open ? 0.12 : row.hovered ? 0.06 : 0)
                }
                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.largeSpacing
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.largeSpacing
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Controls.Label {
                                id: title
                                Layout.fillWidth: true
                                text: root.titleOf(row.modelData)
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                            }
                            Controls.Label {
                                id: detail
                                readonly property string time: new Date(row.modelData.created).toLocaleTimeString(Qt.locale(), Locale.ShortFormat)
                                Layout.fillWidth: true
                                text: row.modelData.user ? KI18n.i18nc("@info the user of a password and the time when it was generated", "%1 · %2", row.modelData.user, time) : time
                                textFormat: Text.PlainText
                                font: Kirigami.Theme.smallFont
                                color: Kirigami.Theme.disabledTextColor
                                elide: Text.ElideRight
                            }
                        }
                        FieldBadge {
                            id: standing
                            text: row.stored ? KI18n.i18nc("@info a generated password that is in the vault", "Saved") : row.modelData.state === "saved" ? KI18n.i18nc("@info the item of a generated password is not in the vault now", "Item deleted") : row.modelData.state === "unsaved" ? KI18n.i18nc("@info a generated password that is not in the vault", "Unsaved") : KI18n.i18nc("@info a generated password that was refused or changed for another", "Not used")
                            ink: row.stored ? Kirigami.Theme.positiveTextColor : row.modelData.state === "unsaved" ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.disabledTextColor
                        }
                    }
                    Loader {
                        Layout.fillWidth: true
                        active: row.open
                        visible: active
                        sourceComponent: actions
                    }
                }
            }
        }
    }

    Component {
        id: actions

        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                SecretText {
                    objectName: "historySecret"
                    Layout.fillWidth: true
                    visible: root.revealed
                    secret: root.revealed ? backend.secret(root.currentId) : ""
                    wrapMode: Text.WrapAnywhere
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: !root.revealed
                    text: "••••••••••••"
                    font.family: Kirigami.Theme.fixedWidthFont.family
                    Accessible.name: KI18n.i18nc("@info", "Hidden password")
                }
                Controls.ToolButton {
                    text: root.revealed ? KI18n.i18nc("@action:button", "Hide Password") : KI18n.i18nc("@action:button", "Show Password")
                    icon.name: root.revealed ? "view-hidden" : "view-visible"
                    display: Controls.AbstractButton.IconOnly
                    onClicked: root.revealed = !root.revealed
                    Controls.ToolTip.visible: hovered || visualFocus
                    Controls.ToolTip.text: text
                }
                Controls.ToolButton {
                    text: KI18n.i18nc("@action:button", "Copy Password")
                    icon.name: "edit-copy"
                    display: Controls.AbstractButton.IconOnly
                    onClicked: root.copy()
                    Controls.ToolTip.visible: hovered || visualFocus
                    Controls.ToolTip.text: text
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                enabled: !backend.busy
                Controls.Button {
                    visible: root.inVault(root.current)
                    text: KI18n.i18nc("@action:button", "Open Item")
                    icon.name: "document-open"
                    enabled: !!root.itemOf(root.current)
                    onClicked: root.openRequested(root.current.item)
                }
                Controls.Button {
                    visible: !root.inVault(root.current)
                    text: root.current?.address || root.itemOf(root.current) ? KI18n.i18nc("@action:button", "Save in Vault") : KI18n.i18nc("@action:button for a generated password", "Create Item…")
                    icon.name: "document-save"
                    onClicked: root.save()
                }
                Item {
                    Layout.fillWidth: true
                }
                DangerButton {
                    text: KI18n.i18nc("@action:button", "Delete")
                    onClicked: root.askRemove()
                }
            }
        }
    }

    Kirigami.PlaceholderMessage {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.largeSpacing * 4
        visible: root.shown.length === 0 && !backend.busy
        icon.name: backend.unreadable ? "dialog-error" : root.entries.length > 0 ? "edit-find" : "password-generate"
        text: backend.unreadable ? KI18n.i18nc("@title placeholder", "The history could not be opened") : root.entries.length > 0 ? KI18n.i18nc("@title placeholder", "No matches") : KI18n.i18nc("@title placeholder", "No generated passwords")
        helpfulAction: backend.unreadable ? retryAction : null
        Kirigami.Action {
            id: retryAction
            text: KI18n.i18nc("@action:button", "Try Again")
            icon.name: "view-refresh"
            onTriggered: backend.load()
        }
    }
    Controls.BusyIndicator {
        anchors.centerIn: parent
        visible: backend.busy && root.entries.length === 0
        running: visible
    }

    component QuestionDialog: Controls.Dialog {
        id: question
        property string message: ""
        property string acceptText: ""
        property string acceptIcon: ""

        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(Kirigami.Units.gridUnit * 22, root.width - Kirigami.Units.gridUnit * 2)
        modal: true
        standardButtons: Controls.Dialog.NoButton
        contentItem: Controls.Label {
            text: question.message
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        footer: Controls.DialogButtonBox {
            Controls.Button {
                text: KI18n.i18nc("@action:button", "Cancel")
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
            }
            Controls.Button {
                text: question.acceptText
                icon.name: question.acceptIcon
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.AcceptRole
            }
        }
    }
    QuestionDialog {
        id: removeDialog
        title: KI18n.i18nc("@title:window", "Delete Password?")
        message: KI18n.i18n("It is not in the vault. You will not be able to recover it.")
        acceptText: KI18n.i18nc("@action:button", "Delete")
        acceptIcon: "edit-delete"
        onAccepted: backend.remove(root.currentId)
    }
    QuestionDialog {
        id: replaceDialog
        property string entryId: ""
        property string itemTitle: ""
        title: KI18n.i18nc("@title:window", "Replace Password?")
        message: KI18n.i18n("“%1” has another password. It will stay in the item's history.", itemTitle)
        acceptText: KI18n.i18nc("@action:button", "Replace")
        acceptIcon: "document-save"
        onAccepted: backend.save(entryId, true)
    }
}
