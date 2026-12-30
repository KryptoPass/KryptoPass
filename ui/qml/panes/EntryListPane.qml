pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

Controls.Pane {
    id: root

    required property bool keysMode
    required property var activeStore
    required property SecretStore storeAdapter
    required property KeyStore keyStore
    required property string scopeTitle
    required property real headerHeight
    property bool entryDraggingEnabled: false
    property bool searchEnabled: true
    property bool contextMenuEnabled: true
    property var newEntryAction: null
    property var editAction: null
    property var moveAction: null
    property var trashAction: null
    property var favoriteAction: null
    property var restoreAction: null
    property var deleteAction: null
    property var copyUsernameAction: null
    property var copyPasswordAction: null
    property var copyTotpAction: null
    property var copyFingerprintAction: null
    readonly property bool hasSearchQuery: activeStore.query.trim().length > 0
    readonly property bool loading: keysMode ? keyStore.controller.busy : storeAdapter.controller.busy
    // Only a failed load counts: a refused save or move is shown by the editor or dialog that
    // made it, never as "the vault did not load".
    readonly property bool loadFailed: keysMode ? !!keyStore.controller.loadError : !!storeAdapter.controller.loadError
    signal deletedElsewhereRequested
    // Items other devices deleted that can still be restored, and how many arrived unseen.
    property int recoverableCount: 0
    property int newlyDeleted: 0
    signal newlyDeletedSeen
    readonly property bool trashView: !keysMode && activeStore.scope === "trash"
    readonly property bool hasCopyActions: !!copyUsernameAction || !!copyPasswordAction || !!copyTotpAction
    readonly property bool hasVaultEntryActions: !!editAction || !!moveAction || !!favoriteAction || !!trashAction
    readonly property bool hasTrashActions: !!restoreAction || !!deleteAction
    readonly property bool hasContextMenuActions: keysMode ? !!copyFingerprintAction : trashView ? hasTrashActions : hasCopyActions || hasVaultEntryActions

    // The shell owns adapter mutations and the editor dialog; this pane reports user intent.
    signal detailRequested
    signal scopeRequested(string scopeId)
    signal selectionRequested(string entryId)
    signal entryOpenRequested(var entry)
    signal contextMenuRequested(string entryId, real x, real y)

    function isContextMenuKey(event) {
        return event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier));
    }

    function requestContextMenuAtItem(entryId, item, x, y) {
        if (!contextMenuEnabled)
            return;
        const point = item.mapToItem(root, x, y);
        contextMenuRequested(entryId, point.x, point.y);
    }

    function requestContextMenuForRow(entryId, item) {
        requestContextMenuAtItem(entryId, item, item.width / 2, item.height / 2);
    }

    function openContextMenu(entryId, x, y) {
        if (!contextMenuEnabled || !hasContextMenuActions || activeStore.selectedId !== entryId || !activeStore.visibleEntries.some(entry => entry.id === entryId))
            return;
        const point = root.mapToItem(contextMenu.parent, x, y);
        contextMenu.popup(point.x, point.y);
    }

    onActiveStoreChanged: contextMenu.close()
    onKeysModeChanged: contextMenu.close()
    onStoreAdapterChanged: contextMenu.close()
    onContextMenuEnabledChanged: {
        if (!contextMenuEnabled)
            contextMenu.close();
    }

    Connections {
        target: root.activeStore
        ignoreUnknownSignals: true
        function onSelectedIdChanged() {
            contextMenu.close();
        }
        function onVisibleEntriesChanged() {
            contextMenu.close();
        }
        function onScopeChanged() {
            contextMenu.close();
        }
        function onQueryChanged() {
            contextMenu.close();
        }
    }

    Connections {
        target: root.storeAdapter.controller
        ignoreUnknownSignals: true
        function onLockedChanged() {
            if (root.storeAdapter.controller.locked)
                contextMenu.close();
        }
    }

    Controls.Menu {
        id: contextMenu
        parent: Controls.Overlay.overlay

        Controls.MenuItem {
            visible: !root.keysMode && !root.trashView && !!root.copyUsernameAction
            action: root.copyUsernameAction
        }
        Controls.MenuItem {
            visible: !root.keysMode && !root.trashView && !!root.copyPasswordAction
            action: root.copyPasswordAction
        }
        Controls.MenuItem {
            visible: !root.keysMode && !root.trashView && !!root.copyTotpAction
            action: root.copyTotpAction
        }
        Controls.MenuSeparator {
            visible: !root.keysMode && !root.trashView && root.hasCopyActions && root.hasVaultEntryActions
        }
        Controls.MenuItem {
            visible: !root.keysMode && !root.trashView && !!root.editAction
            action: root.editAction
        }
        Controls.MenuItem {
            visible: !root.keysMode && !root.trashView && !!root.moveAction
            action: root.moveAction
        }
        Controls.MenuItem {
            visible: !root.keysMode && !root.trashView && !!root.favoriteAction
            action: root.favoriteAction
        }
        Controls.MenuSeparator {
            visible: !root.keysMode && !root.trashView && !!root.trashAction && (!!root.editAction || !!root.moveAction || !!root.favoriteAction)
        }
        Controls.MenuItem {
            visible: !root.keysMode && !root.trashView && !!root.trashAction
            action: root.trashAction
        }
        Controls.MenuItem {
            visible: root.trashView && !!root.restoreAction
            action: root.restoreAction
        }
        Controls.MenuSeparator {
            visible: root.trashView && !!root.restoreAction && !!root.deleteAction
        }
        Controls.MenuItem {
            visible: root.trashView && !!root.deleteAction
            action: root.deleteAction
        }
        Controls.MenuItem {
            visible: root.keysMode && !!root.copyFingerprintAction
            action: root.copyFingerprintAction
        }
    }

    Controls.SplitView.preferredWidth: Kirigami.Units.gridUnit * 18
    Controls.SplitView.minimumWidth: Kirigami.Units.gridUnit * 13
    padding: 0
    Kirigami.Theme.inherit: false
    Kirigami.Theme.colorSet: Kirigami.Theme.View

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        PanelHeader {
            Layout.fillWidth: true
            headerHeight: root.headerHeight
            contentItem: RowLayout {
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 3
                    text: root.scopeTitle
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
                Controls.ToolButton {
                    visible: root.trashView
                    enabled: !root.storeAdapter.controller.locked && !root.storeAdapter.controller.busy
                    text: root.recoverableCount > 0 ? KI18n.i18nc("@action:button", "Deleted on Other Devices (%1)…", root.recoverableCount) : KI18n.i18nc("@action:button", "Deleted on Other Devices…")
                    display: Controls.AbstractButton.IconOnly
                    icon.name: "edit-undo-history"
                    onClicked: root.deletedElsewhereRequested()
                    Controls.ToolTip.visible: hovered || visualFocus
                    Controls.ToolTip.text: text
                }
                Controls.ToolButton {
                    id: sortButton
                    readonly property bool byTitle: root.storeAdapter.sortOrder === "title"
                    readonly property bool descending: root.storeAdapter.sortDescending
                    visible: !root.keysMode
                    text: KI18n.i18nc("@action:button", "Sort Items")
                    display: Controls.AbstractButton.IconOnly
                    icon.name: descending ? "view-sort-descending" : "view-sort-ascending"
                    down: pressed || sortMenu.visible
                    Accessible.role: Accessible.ButtonMenu
                    onClicked: sortMenu.popup(sortButton, 0, sortButton.height)
                    Controls.ToolTip.visible: (hovered || visualFocus) && !sortMenu.visible
                    Controls.ToolTip.text: text
                    Controls.ButtonGroup {
                        id: orderGroup
                    }
                    Controls.ButtonGroup {
                        id: directionGroup
                    }
                    // The items act on `checked`: their Alt+letter checks them without `triggered`.
                    Controls.Menu {
                        id: sortMenu
                        RadioMenuItem {
                            text: KI18n.i18nc("@item:inmenu sort by", "Name")
                            checked: sortButton.byTitle
                            Controls.ButtonGroup.group: orderGroup
                            onCheckedChanged: if (checked)
                                root.storeAdapter.setSortOrder("title")
                        }
                        RadioMenuItem {
                            text: KI18n.i18nc("@item:inmenu sort by", "Date Modified")
                            checked: root.storeAdapter.sortOrder === "modified"
                            Controls.ButtonGroup.group: orderGroup
                            onCheckedChanged: if (checked)
                                root.storeAdapter.setSortOrder("modified")
                        }
                        RadioMenuItem {
                            text: KI18n.i18nc("@item:inmenu sort by", "Date Created")
                            checked: root.storeAdapter.sortOrder === "added"
                            Controls.ButtonGroup.group: orderGroup
                            onCheckedChanged: if (checked)
                                root.storeAdapter.setSortOrder("added")
                        }
                        Controls.MenuSeparator {}
                        // The usual direction of each order comes first.
                        RadioMenuItem {
                            readonly property bool direction: !sortButton.byTitle
                            text: sortButton.byTitle ? KI18n.i18nc("@item:inmenu sort direction", "A → Z") : KI18n.i18nc("@item:inmenu sort direction", "Newest First")
                            checked: sortButton.descending === direction
                            Controls.ButtonGroup.group: directionGroup
                            onCheckedChanged: if (checked)
                                root.storeAdapter.setSortDescending(direction)
                        }
                        RadioMenuItem {
                            readonly property bool direction: sortButton.byTitle
                            text: sortButton.byTitle ? KI18n.i18nc("@item:inmenu sort direction", "Z → A") : KI18n.i18nc("@item:inmenu sort direction", "Oldest First")
                            checked: sortButton.descending === direction
                            Controls.ButtonGroup.group: directionGroup
                            onCheckedChanged: if (checked)
                                root.storeAdapter.setSortDescending(direction)
                        }
                        Controls.MenuSeparator {}
                        Controls.MenuItem {
                            text: KI18n.i18nc("@option:check", "Favorites First")
                            checkable: true
                            checked: root.storeAdapter.favoritesFirst
                            onCheckedChanged: root.storeAdapter.setFavoritesFirst(checked)
                        }
                    }
                }
            }
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            visible: !root.keysMode && root.newlyDeleted > 0 && !root.storeAdapter.controller.locked
            type: Kirigami.MessageType.Information
            text: KI18n.i18np("Another device deleted %1 item.", "Another device deleted %1 items.", root.newlyDeleted)
            actions: [
                Kirigami.Action {
                    text: KI18n.i18nc("@action:button", "Review…")
                    icon.name: "edit-undo-history"
                    enabled: !root.storeAdapter.controller.busy
                    onTriggered: root.deletedElsewhereRequested()
                },
                Kirigami.Action {
                    text: KI18n.i18nc("@action:button", "Dismiss")
                    icon.name: "dialog-close"
                    onTriggered: root.newlyDeletedSeen()
                }
            ]
        }
        Controls.Label {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            visible: !root.keysMode && root.hasSearchQuery && !root.storeAdapter.controller.locked && (root.storeAdapter.searchController.queryRejected || root.storeAdapter.searchController.building || root.storeAdapter.searchController.incomplete)
            text: root.storeAdapter.searchController.queryRejected ? KI18n.i18n("That text cannot be searched. Try another one.") : root.storeAdapter.searchController.building ? KI18n.i18nc("@info:progress", "Preparing the search…") : KI18n.i18n("Some results may be missing.")
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            color: Kirigami.Theme.disabledTextColor
        }
        Controls.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            // Each scope up to the list passes the focus on, so the arrows work after Escape.
            focus: true
            AppListView {
                id: entryList
                model: root.activeStore.visibleEntries
                currentIndex: root.activeStore.visibleEntries.findIndex(e => e.id === root.activeStore.selectedId)
                focus: true
                activeFocusOnTab: true
                // The view sets its own index to the first row whenever the list changes, so the
                // selection follows the keys and never the index.
                keyNavigationEnabled: false
                Accessible.role: Accessible.List
                function moveSelection(step: int) {
                    const entries = root.activeStore.visibleEntries;
                    if (!entries.length)
                        return;
                    const selected = entries.findIndex(entry => entry.id === root.activeStore.selectedId);
                    const beside = selected < 0 && !root.keysMode ? root.storeAdapter.besideDeparted(step) : null;
                    const next = beside || entries[Math.max(0, Math.min(selected + step, entries.length - 1))];
                    root.selectionRequested(next.id);
                }
                Keys.onPressed: function (event) {
                    if (event.modifiers === Qt.NoModifier || event.modifiers === Qt.KeypadModifier) {
                        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
                            entryList.moveSelection(event.key === Qt.Key_Down ? 1 : -1);
                            event.accepted = true;
                            return;
                        }
                    }
                    if (!root.contextMenuEnabled || !root.isContextMenuKey(event))
                        return;
                    const entries = root.activeStore.visibleEntries;
                    const index = entryList.currentIndex;
                    if (index < 0 || index >= entries.length)
                        return;
                    const row = entryList.itemAtIndex(index);
                    if (row)
                        root.requestContextMenuForRow(entries[index].id, row);
                    else
                        root.requestContextMenuAtItem(entries[index].id, entryList, entryList.width / 2, entryList.height / 2);
                    event.accepted = true;
                }
                section.property: root.keysMode ? "" : "section"
                section.delegate: Kirigami.ListSectionHeader {
                    required property string section
                    width: entryList.width
                    text: root.storeAdapter.sectionTitle(section)
                }
                delegate: Loader {
                    id: rowLoader
                    required property var modelData
                    width: entryList.width
                    sourceComponent: root.keysMode ? keyRow : secretRow
                    Component {
                        id: keyRow
                        KeyListDelegate {
                            id: keyDelegate
                            focus: true
                            entry: rowLoader.modelData
                            primary: root.keyStore.isPrimary(entry.id)
                            highlighted: root.keyStore.selectedId === entry.id
                            onClicked: {
                                root.selectionRequested(entry.id);
                                entryList.forceActiveFocus();
                                root.detailRequested();
                            }
                            Keys.onPressed: function (event) {
                                if (root.contextMenuEnabled && root.isContextMenuKey(event)) {
                                    root.requestContextMenuForRow(entry.id, keyDelegate);
                                    event.accepted = true;
                                }
                            }
                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                enabled: root.contextMenuEnabled
                                onTapped: function (eventPoint, button) {
                                    root.requestContextMenuAtItem(keyDelegate.entry.id, keyDelegate, eventPoint.position.x, eventPoint.position.y);
                                }
                            }
                        }
                    }
                    Component {
                        id: secretRow
                        Controls.ItemDelegate {
                            id: entryDelegate
                            focus: true
                            readonly property var modelData: rowLoader.modelData
                            readonly property var relatedEntry: root.storeAdapter.relatedEntryFor(modelData)
                            // The identifier (a login's username, a server's host) tells apart items
                            // that share a title; without one the type name stands in, since the icon
                            // already carries it and the folder lives in the sidebar.
                            readonly property string subtitleBase: modelData.identifier && modelData.identifier.length > 0 ? modelData.identifier : root.storeAdapter.kindName(modelData.kind)
                            readonly property string subtitleText: subtitleBase + (relatedEntry ? KI18n.i18nc("@label suffix of an item subtitle", " · Linked to %1", relatedEntry.title) : modelData.relatedEntryId ? KI18n.i18nc("@label suffix of an item subtitle", " · Linked") : "")
                            text: modelData.title
                            Accessible.name: modelData.title
                            Accessible.description: subtitleText
                            icon.name: root.storeAdapter.defaultIcon(modelData)
                            icon.width: Kirigami.Units.iconSizes.smallMedium
                            icon.height: Kirigami.Units.iconSizes.smallMedium
                            highlighted: root.activeStore.selectedId === modelData.id
                            topPadding: Kirigami.Units.largeSpacing
                            bottomPadding: Kirigami.Units.largeSpacing
                            leftPadding: Kirigami.Units.largeSpacing
                            rightPadding: Kirigami.Units.largeSpacing
                            onClicked: {
                                root.selectionRequested(modelData.id);
                                entryList.forceActiveFocus();
                                root.detailRequested();
                            }
                            onDoubleClicked: {
                                if (!root.keysMode && !modelData.trashed && !root.storeAdapter.controller.busy)
                                    root.entryOpenRequested(modelData);
                            }
                            Keys.onPressed: function (event) {
                                if (root.contextMenuEnabled && root.isContextMenuKey(event)) {
                                    root.requestContextMenuForRow(modelData.id, entryDelegate);
                                    event.accepted = true;
                                }
                            }
                            TapHandler {
                                acceptedButtons: Qt.RightButton
                                enabled: root.contextMenuEnabled
                                onTapped: function (eventPoint, button) {
                                    root.requestContextMenuAtItem(entryDelegate.modelData.id, entryDelegate, eventPoint.position.x, eventPoint.position.y);
                                }
                            }
                            DragHandler {
                                id: entryDrag
                                target: null
                                acceptedButtons: Qt.LeftButton
                                enabled: root.entryDraggingEnabled && !entryDelegate.modelData.trashed
                                function positionPreview() {
                                    const point = entryDelegate.mapToItem(dragPreview.parent, centroid.position.x, centroid.position.y);
                                    dragPreview.x = point.x;
                                    dragPreview.y = point.y;
                                }
                                onActiveTranslationChanged: {
                                    if (active)
                                        positionPreview();
                                }
                                onActiveChanged: {
                                    if (active) {
                                        positionPreview();
                                        dragPreview.Drag.active = true;
                                    } else if (dragPreview.Drag.active) {
                                        dragPreview.Drag.drop();
                                        dragPreview.Drag.active = false;
                                    }
                                }
                            }
                            Shortcut {
                                sequence: "Esc"
                                enabled: dragPreview.Drag.active
                                onActivated: dragPreview.Drag.cancel()
                            }
                            Rectangle {
                                id: dragPreview
                                parent: Controls.Overlay.overlay
                                readonly property string entryId: entryDelegate.modelData.id
                                readonly property var storeAdapter: root.storeAdapter
                                visible: Drag.active
                                z: 1000
                                width: dragRow.implicitWidth + Kirigami.Units.largeSpacing * 2
                                height: dragRow.implicitHeight + Kirigami.Units.smallSpacing * 4
                                radius: Kirigami.Units.cornerRadius
                                color: Kirigami.Theme.backgroundColor
                                border.color: Kirigami.Theme.highlightColor
                                Drag.source: dragPreview
                                Drag.keys: ["org.kryptopass.entry"]
                                Drag.supportedActions: Qt.MoveAction
                                Drag.proposedAction: Qt.MoveAction
                                RowLayout {
                                    id: dragRow
                                    anchors.centerIn: parent
                                    EntryIcon {
                                        imageSource: entryDelegate.modelData.iconSource || ""
                                        fallbackIcon: entryDelegate.icon.name
                                    }
                                    Controls.Label {
                                        id: dragLabel
                                        text: entryDelegate.text
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        Layout.preferredWidth: Math.min(implicitWidth, Kirigami.Units.gridUnit * 14)
                                    }
                                }
                            }
                            Keys.onReturnPressed: clicked()
                            Keys.onEnterPressed: clicked()
                            contentItem: RowLayout {
                                EntryIcon {
                                    imageSource: root.keysMode ? "" : entryDelegate.modelData.iconSource || ""
                                    fallbackIcon: entryDelegate.icon.name
                                    selected: entryDelegate.highlighted || entryDelegate.down
                                    Layout.preferredWidth: entryDelegate.icon.width
                                    Layout.preferredHeight: entryDelegate.icon.height
                                }
                                Kirigami.TitleSubtitle {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText
                                    title: entryDelegate.text
                                    subtitle: entryDelegate.subtitleText
                                    selected: entryDelegate.highlighted || entryDelegate.down
                                    font: entryDelegate.font
                                    subtitleFont: entryDelegate.font
                                }
                                // A whole-vault search spans folders, so each hit says where it lives;
                                // dropped the rest of the time, since the list is already inside one folder.
                                RowLayout {
                                    visible: !root.keysMode && root.hasSearchQuery && ["all", "favorites"].includes(root.storeAdapter.listScope) && !!entryDelegate.modelData.folder
                                    spacing: Kirigami.Units.smallSpacing
                                    Layout.maximumWidth: Kirigami.Units.gridUnit * 6
                                    Kirigami.Icon {
                                        source: root.storeAdapter.folderIcon(entryDelegate.modelData.folder)
                                        selected: entryDelegate.highlighted || entryDelegate.down
                                        Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                        Layout.preferredHeight: width
                                    }
                                    Controls.Label {
                                        Layout.fillWidth: true
                                        text: root.storeAdapter.folderName(entryDelegate.modelData.folder)
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        font: Kirigami.Theme.smallFont
                                        color: entryDelegate.highlighted || entryDelegate.down ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.disabledTextColor
                                    }
                                }
                                Kirigami.Icon {
                                    visible: !root.keysMode && !!entryDelegate.modelData.favorite
                                    source: "rating"
                                    selected: entryDelegate.highlighted || entryDelegate.down
                                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                    Layout.preferredHeight: width
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Kirigami.PlaceholderMessage {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.largeSpacing * 4
        visible: entryList.count === 0
        helpfulAction: root.loadFailed || (root.hasSearchQuery && !root.loading) ? emptyListAction : !root.keysMode && !root.loading && !root.storeAdapter.controller.locked ? emptyCreateAction : null
        icon.name: root.keysMode && root.keyStore.controller.loadError ? "dialog-error" : root.hasSearchQuery ? "edit-find" : root.keysMode ? "view-certificate" : root.storeAdapter.controller.loadError ? "dialog-error" : "document-new"
        text: root.keysMode ? (root.keyStore.controller.busy ? KI18n.i18nc("@info:progress", "Loading keys…") : root.keyStore.controller.loadError ? KI18n.i18nc("@title placeholder", "Keys unavailable") : root.hasSearchQuery ? KI18n.i18nc("@title placeholder", "No matches") : KI18n.i18nc("@title placeholder", "No keys in this view")) : root.storeAdapter.controller.busy ? KI18n.i18nc("@info:progress", "Loading items…") : root.storeAdapter.controller.loadError ? KI18n.i18nc("@title placeholder", "The vault could not be opened") : root.hasSearchQuery ? KI18n.i18nc("@title placeholder", "No matches") : KI18n.i18nc("@title placeholder", "No items here")
        Controls.Button {
            Layout.alignment: Qt.AlignHCenter
            readonly property int matches: root.keysMode ? 0 : root.storeAdapter.matchesEverywhere
            visible: !root.keysMode && root.hasSearchQuery && !root.loading && root.storeAdapter.listScope !== "all" && matches > 0
            text: KI18n.i18ncp("@action:button", "Search “%2” in the whole vault (%1)", "Search “%2” in the whole vault (%1)", matches, root.activeStore.query.trim())
            icon.name: "edit-find"
            flat: true
            onClicked: root.storeAdapter.searchWholeVault()
        }
        explanation: root.keysMode ? (root.keyStore.controller.loadError ? KI18n.i18n("Retry loading or check the error details.") : root.keyStore.controller.busy ? KI18n.i18n("Reading the local GnuPG keyring.") : root.hasSearchQuery ? KI18n.i18n("Try another name, email or fingerprint.") : KI18n.i18n("Keys from the local GnuPG keyring will appear here.")) : root.storeAdapter.controller.loadError ? root.storeAdapter.controller.loadError : !root.storeAdapter.controller.busy && root.hasSearchQuery ? KI18n.i18n("Try another name, folder or type.") : ""
    }
    // Part of the placeholder, so it always sits below its text however long that is.
    Kirigami.Action {
        id: emptyListAction
        text: root.loadFailed ? KI18n.i18nc("@action:button", "Retry") : KI18n.i18nc("@action:button", "Clear Search")
        icon.name: root.loadFailed ? "view-refresh" : "edit-clear"
        enabled: !root.loading && (root.loadFailed || root.searchEnabled)
        onTriggered: {
            if (root.loadFailed)
                root.keysMode ? root.keyStore.controller.refreshKeys() : root.storeAdapter.controller.loadStore();
            else
                root.activeStore.query = "";
        }
    }
    Kirigami.Action {
        id: emptyCreateAction
        text: KI18n.i18nc("@action:button", "Create Item…")
        icon.name: "document-new"
        enabled: !root.loading && !root.storeAdapter.controller.locked && !!root.newEntryAction
        onTriggered: {
            if (root.newEntryAction)
                root.newEntryAction.trigger();
        }
    }
}
