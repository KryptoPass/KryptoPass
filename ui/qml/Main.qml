pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kryptopass.desktop
import org.kryptopass.desktop as Backend
import org.kde.ki18n

Controls.ApplicationWindow {
    id: root
    width: Kirigami.Units.gridUnit * 76
    height: Kirigami.Units.gridUnit * 45
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 24
    // A session autostart (`--background`) stays hidden and locked while there is a
    // tray surface to bring it back; without one the window opens as usual.
    readonly property bool hasTraySurface: shell.plasmoidAvailable || (shell.trayAvailable && shell.showTrayIcon)
    visible: !(shell.launchBackground && hasTraySurface)
    // Qt appends the display name unless the title already is it.
    title: Application.displayName
    LayoutMirroring.enabled: Qt.locale().textDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true
    Backend.ShellController {
        id: shell
        onActivationRequested: function (action, backup) {
            if (action)
                launchActionTimer.run(action);
            if (backup.toString())
                backupWindow.openForRestoreFile(backup);
        }
    }
    Backend.KRunnerSettingsController {
        id: krunnerSettingsController
    }
    Backend.BrowsersController {
        id: browsersController
    }
    Backend.PeersController {
        id: deviceController
    }
    Component.onDestruction: deviceController.shutdownResumeOwner()
    SecretStore {
        id: store
        objectName: "secretStore"
    }
    // Exchanges vault changes with paired phones while the vault is unlocked.
    property bool vaultReloadPending: false
    Timer {
        interval: 5000
        repeat: true
        running: !store.controller.locked && (root.vaultReloadPending || deviceController.vaultSyncPeers.length > 0)
        onTriggered: {
            if (root.mutationsBlocked || editor.opened)
                return;
            if (root.vaultReloadPending) {
                root.vaultReloadPending = false;
                store.controller.loadStore();
                return;
            }
            deviceController.runVaultMirror();
        }
    }
    Connections {
        target: deviceController
        // A phone offered its vault identity: show the review dialog.
        function onInboundKeyTransferChanged() {
            if (!devicesWindow.opened && deviceController.inboundKeyTransfer.indexOf("\"visible\":true") !== -1)
                devicesWindow.open();
        }
        function onVaultMirrorPulled() {
            root.reloadVault();
        }
    }
    // Items another device deleted while this window was running, until they are reviewed.
    property int newlyDeleted: 0
    property int knownRecoverable: -1
    Connections {
        target: devicesWindow
        function onRecoverableCountChanged() {
            const count = devicesWindow.recoverableCount;
            if (count < 0)
                return;
            if (root.knownRecoverable >= 0 && count > root.knownRecoverable) {
                root.newlyDeleted += count - root.knownRecoverable;
                root.reloadVault();
            }
            root.knownRecoverable = count;
        }
    }
    BusApprovalWindow {
        id: busApprovalWindow
        shellController: shell
    }
    // Loaded apart: without KDE's layer-shell module only this window is missing.
    Loader {
        id: accountPicker
        Component.onCompleted: setSource("windows/AccountPicker.qml", {
            shellController: shell,
            store: store
        })
    }
    Loader {
        Component.onCompleted: setSource("windows/NewPasswordPanel.qml", {
            shellController: shell,
            store: store
        })
    }
    Loader {
        Component.onCompleted: setSource("windows/SavedLoginPanel.qml", {
            shellController: shell
        })
    }
    Loader {
        Component.onCompleted: setSource("windows/AdjustedPasswordNotice.qml", {
            shellController: shell
        })
    }
    Connections {
        target: shell
        enabled: accountPicker.status === Loader.Error
        function onBusActionRequested(action) {
            const choice = action === "fillChoiceChanged" ? JSON.parse(shell.fillChoice()) : null;
            const password = action === "newPasswordChanged" ? JSON.parse(shell.newPassword()) : null;
            const login = action === "loginEditChanged" ? JSON.parse(shell.loginEdit()) : null;
            if (login)
                shell.answerLoginEdit(login.id, "", "");
            else if (choice)
                shell.answerFillChoice(choice.id, -1);
            else if (password)
                shell.answerNewPassword(password.id, "", -1, "{}");
            else
                return;
            root.notify(KI18n.i18nc("@info", "Filling web pages needs KDE's layer-shell-qt and libplasma packages."), "error");
        }
    }
    DevicesWindow {
        id: devicesWindow
        transientParent: root
        controller: deviceController
        keyStore: keys
        vaultLocked: root.viewsLocked
        receivingKey: firstRun.receivingFromPhone
        Component.onCompleted: {
            if (shell.launchDevices)
                open();
        }
        onCopyRequested: function (code) {
            secureClipboard.copySensitive(code);
        }
    }
    // What the vault Sync status is, shared by the footer indicator and its popover. It reports
    // Sync only: an error of the vault or of an action (a refused save, say) belongs where that
    // action happened, never in the Sync cloud.
    SyncStatusModel {
        id: syncStatus
        controller: deviceController
        host: devicesWindow
    }
    // Views that must stay closed while the vault is locked. The first-run
    // setup counts as locked too, but it must still be able to restore a backup.
    readonly property bool viewsLocked: store.controller.locked && !store.controller.setupRequired
    Repeater {
        model: [devicesWindow, backupWindow, importWindow, syncPopover, moveDialog, folderMoveDialog, deleteEntryDialog, deleteFolderDialog, deletedElsewhereDialog, addIdentity, mainKeyOperationDialog, keyErrorDialog, passwordGenerator]
        LockGuard {
            required property var modelData
            target: modelData
            locked: root.viewsLocked
        }
    }
    KeyStore {
        id: keys
        objectName: "keyStore"
        primaryKey: store.controller.primaryKey
        onPrimaryKeyRequested: fingerprint => store.controller.setPrimaryKey(fingerprint)
    }
    property bool keysMode: false
    // Nothing is left to ask: the window may close and the application end.
    property bool allowClose: false
    property string pendingOperation: ""
    property string pendingOperationId: ""
    property string pendingSensitiveAction: ""
    property url pendingVaultPath: ""
    property string closeMessage: ""
    readonly property bool storeOperationBusy: store.controller.busy || store.controller.editorBusy || store.controller.saving
    readonly property bool mutationsBlocked: storeOperationBusy || backupWindow.busy || importWindow.busy || editor.savePending || folderEditor.pending
    readonly property bool sensitiveTransitionBlocked: store.controller.busy || store.controller.saving || backupWindow.busy || importWindow.busy || editor.savePending || folderEditor.pending || keys.controller.operationBusy
    readonly property bool localStoreErrorVisible: (editor.opened && !!editor.saveError) || (folderEditor.opened && !!folderEditor.saveError) || (moveDialog.opened && !!moveDialog.operationError) || (folderMoveDialog.opened && !!folderMoveDialog.operationError) || (deleteEntryDialog.opened && !!deleteEntryDialog.operationError) || (deleteFolderDialog.opened && !!deleteFolderDialog.operationError)
    readonly property var activeStore: keysMode ? keys : store
    function selectSection(showKeys) {
        if (keysMode === showKeys) {
            panes.showPane(1);
            return;
        }
        editor.guardNavigation(function () {
            root.applySection(showKeys);
        });
    }
    function selectScope(showKeys, scopeId) {
        if (keysMode === showKeys && (showKeys ? keys.scope : store.listScope) === scopeId) {
            panes.showPane(1);
            return;
        }
        editor.guardNavigation(function () {
            root.applySection(showKeys);
            root.activeStore.selectScope(scopeId);
            panes.showPane(1);
        });
    }
    function syncFavoriteActionCheck() {
        favoriteEntryAction.checked = Qt.binding(() => !!store.selected?.favorite);
    }
    function syncSectionActionChecks() {
        showVaultAction.checked = Qt.binding(() => !root.keysMode);
        showKeysAction.checked = Qt.binding(() => root.keysMode);
    }
    function syncScopeActionChecks() {
        showAllAction.checked = Qt.binding(() => !root.keysMode && store.scope === "all");
        showFavoritesAction.checked = Qt.binding(() => !root.keysMode && store.scope === "favorites");
        showTrashAction.checked = Qt.binding(() => !root.keysMode && store.scope === "trash");
    }
    function applySection(showKeys) {
        if (keysMode === showKeys)
            return;
        keysMode = showKeys;
        search.text = activeStore.query;
        panes.showPane(1);
        if (showKeys) {
            store.controller.selectEntry("");
            keys.controller.refreshKeys();
            keys.contactsController.refreshContacts();
        } else {
            store.controller.selectEntry(store.selectedId);
        }
    }
    function navigateToRelatedEntry(entry) {
        if (!entry)
            return;
        const target = store.entries.find(candidate => candidate.id === entry.id);
        if (!target)
            return;
        store.navigateToEntry(target);
    }
    function openItem(id: string) {
        const entry = store.entries.find(candidate => candidate.id === id);
        if (!entry)
            return;
        passwordHistory.close();
        passwordGenerator.close();
        revealWindow();
        editor.guardNavigation(function () {
            root.applySection(false);
            store.navigateToEntry(entry);
            panes.showPane(2);
        });
    }
    function beginOperation(name, id) {
        pendingOperation = name;
        pendingOperationId = id || "";
    }
    function cancelSensitiveTransition() {
        pendingSensitiveAction = "";
        pendingVaultPath = "";
    }
    function unlockVault() {
        // The selection opens once GnuPG confirms access (onLockedChanged).
        store.controller.unlockVault();
    }
    /// The phone the key came from in the first run: Sync starts with it once the new
    /// vault is open. An import waits in `setupImport`.
    property string syncDeviceWhenOpen: ""
    function continueSetup() {
        if (store.controller.locked)
            return;
        if (syncDeviceWhenOpen.length > 0) {
            const deviceId = syncDeviceWhenOpen;
            syncDeviceWhenOpen = "";
            console.info("First run: turning Sync on with the phone the key came from");
            deviceController.enableVaultSync(deviceId, store.controller.primaryKey);
            // Its page says what is left to do on the phone.
            devicesWindow.open();
            devicesWindow.openDevice({
                deviceId: deviceId
            });
        }
    }
    /// Shows the window, which may be in the tray, before asking or explaining something.
    function revealWindow() {
        if (!visible || visibility === Window.Minimized)
            showNormal();
        raise();
        requestActivate();
    }
    /// Says why locking, switching vaults or quitting cannot go on now.
    function refuseTransition() {
        cancelSensitiveTransition();
        revealWindow();
        showCloseMessage(editor.modalOpen && !sensitiveTransitionBlocked ? KI18n.i18n("Close the open dialog to continue.") : KI18n.i18n("Wait for the current operation to finish."));
    }
    function closeSideWindows() {
        for (const side of [passwordGenerator, moveDialog, folderMoveDialog, deleteEntryDialog, deleteFolderDialog, deletedElsewhereDialog, keyErrorDialog, importWindow, backupWindow, mainKeyOperationDialog, devicesWindow]) {
            if (side.opened)
                side.close();
        }
    }
    function requestLock() {
        if (store.controller.locked) {
            unlockVault();
            return;
        }
        if (sensitiveTransitionBlocked) {
            refuseTransition();
            return;
        }
        pendingSensitiveAction = "lock";
        pendingVaultPath = "";
        continueSensitiveTransition();
    }
    function requestActiveVault(path) {
        if (sensitiveTransitionBlocked) {
            refuseTransition();
            return;
        }
        pendingSensitiveAction = "switch";
        pendingVaultPath = path;
        continueSensitiveTransition();
    }
    function continueSensitiveTransition() {
        if ((folderEditor.opened && folderEditor.dirty) || (editor.opened && editor.dirty))
            revealWindow();
        if (pendingSensitiveAction === "lock" && folderEditor.opened) {
            folderEditor.requestVaultLock();
            return;
        }
        if (pendingSensitiveAction === "switch" && folderEditor.opened) {
            folderEditor.requestVaultSwitch();
            return;
        }

        closeSideWindows();
        if (!editor.opened || editor.waitingForEditor) {
            completeSensitiveTransition();
            return;
        }
        if (!editor.guardNavigation(() => root.completeSensitiveTransition()))
            refuseTransition();
    }
    function completeSensitiveTransition() {
        if (sensitiveTransitionBlocked) {
            refuseTransition();
            return;
        }
        const action = pendingSensitiveAction;
        const path = pendingVaultPath;
        cancelSensitiveTransition();
        if (action === "lock" || action === "switch")
            editor.closeAndClear();
        if (action === "lock") {
            if (folderEditor.opened)
                folderEditor.clearAndClose();
            passwordHistory.close();
            if (passwordGenerator.opened)
                passwordGenerator.close();
            secureClipboard.clearOwned();
            store.controller.lockVault();
        } else if (action === "switch") {
            store.controller.setActiveVault(path);
        }
    }
    function failPendingOperation() {
        pendingOperation = "";
        pendingOperationId = "";
    }
    function showCloseMessage(message) {
        closeMessage = "";
        if (folderEditor.opened)
            folderEditor.saveError = message;
        else if (moveDialog.opened)
            moveDialog.operationError = message;
        else if (deleteEntryDialog.opened)
            deleteEntryDialog.operationError = message;
        else if (deleteFolderDialog.opened)
            deleteFolderDialog.operationError = message;
        else if (editor.opened)
            editor.saveError = message;
        else {
            closeMessage = message;
            closeMessageTimer.restart();
        }
    }
    function notify(message, severity, timeoutMs, action) {
        toastHost.show(message, severity, timeoutMs, action);
    }
    /// Whether the application may end now. If not, it asks about unsaved changes, which
    /// ends in `approveWindowClose`, or says what is in the way.
    function readyToQuit(): bool {
        if (sensitiveTransitionBlocked) {
            refuseTransition();
            return false;
        }
        if (folderEditor.opened && folderEditor.dirty) {
            revealWindow();
            showCloseMessage(KI18n.i18n("Save or discard the folder changes to quit."));
            return false;
        }
        closeSideWindows();
        if (editor.waitingForEditor || !(editor.opened || editor.loaded))
            return true;
        if (editor.dirty)
            revealWindow();
        if (!editor.requestWindowClose())
            refuseTransition();
        return false;
    }
    function approveWindowClose() {
        if (sensitiveTransitionBlocked)
            refuseTransition();
        else
            finishQuit();
    }
    function finishQuit() {
        editor.closeAndClear();
        if (folderEditor.opened)
            folderEditor.clearAndClose();
        passwordHistory.close();
        if (passwordGenerator.opened)
            passwordGenerator.close();
        store.controller.clearSensitiveState();
        secureClipboard.clearOwned();
        allowClose = true;
        // quitOnLastWindowClosed is off (application.cpp), and a window that was never
        // shown does not even report that it closes.
        Qt.callLater(Qt.quit);
    }
    function requestQuit() {
        if (readyToQuit())
            finishQuit();
    }
    // Unlocking for another program shows only GnuPG's prompt; this window
    // appears when there is something to explain.
    property bool unlockingForBus: false
    function unlockForBus() {
        if (store.controller.setupRequired) {
            handleTrayAction("show");
            shell.reportUnlockDismissed();
            return;
        }
        root.unlockingForBus = true;
        unlockVault();
        Qt.callLater(settleUnlockForBus);
    }
    function settleUnlockForBus() {
        if (!root.unlockingForBus || store.controller.unlocking)
            return;
        root.unlockingForBus = false;
        if (!store.controller.locked)
            return;
        shell.reportUnlockDismissed();
        if (store.controller.errorMessage.length > 0)
            handleTrayAction("show");
    }
    // How the window goes back once unlocked, when it only appeared because another
    // program asked for it. `Window.AutomaticVisibility` leaves it open.
    property int afterUnlock: Window.AutomaticVisibility
    // org.kryptopass.Vault (kp-bus): the widget, KRunner and the CLI.
    // The vault changed outside the window; whatever is being edited goes first.
    function reloadVault() {
        if (store.controller.locked)
            return;
        if (root.mutationsBlocked || store.controller.busy || editor.opened)
            root.vaultReloadPending = true;
        else
            store.controller.loadStore();
    }
    function handleBusAction(action, argument) {
        if (action === "requestUnlock") {
            const before = root.visible ? root.visibility : Window.Hidden;
            handleTrayAction("show");
            if (store.controller.locked && (before === Window.Hidden || before === Window.Minimized))
                root.afterUnlock = before;
        } else if (action === "unlock")
            unlockForBus();
        else if (action === "show")
            handleTrayAction("show");
        else if (action === "newItem")
            handleTrayAction("newEntry");
        else if (action === "search") {
            handleTrayAction("show");
            if (!store.controller.locked && !root.keysMode) {
                store.query = argument;
                findAction.trigger();
            }
        } else if (action === "configure")
            handleTrayAction("configureApp");
        else if (action === "showDevices")
            handleTrayAction("devices");
        else if (action === "lock") {
            if (!store.controller.locked)
                store.controller.lockForSession();
        } else if (action === "requestLock") {
            if (!store.controller.locked)
                requestLock();
        } else if (action === "syncNow")
            deviceController.retryVaultSync(argument);
        else if (action === "vaultChanged")
            root.reloadVault();
        else if (action === "showUnsavedPasswords") {
            if (!store.controller.locked) {
                revealWindow();
                passwordHistory.openHistory(true);
            }
        }
        else if (action === "approvalsChanged" || action === "showApproval") {
            busApprovalWindow.refresh();
            if (action === "showApproval" && busApprovalWindow.visible) {
                busApprovalWindow.raise();
                busApprovalWindow.requestActivate();
            }
        }
    }
    function handleTrayAction(action) {
        root.afterUnlock = Window.AutomaticVisibility;
        if (action === "show") {
            showNormal();
            raise();
            requestActivate();
        } else if (action === "newEntry") {
            showNormal();
            raise();
            requestActivate();
            newEntry.trigger();
        } else if (action === "find") {
            showNormal();
            raise();
            requestActivate();
            findAction.trigger();
        } else if (action === "lockVault") {
            if (store.controller.locked) {
                showNormal();
                raise();
                requestActivate();
            }
            // Not the action: disabled while something runs, it would do nothing.
            requestLock();
        } else if (action === "devices") {
            showNormal();
            raise();
            requestActivate();
            devicesWindow.open();
        } else if (action === "configureApp")
            settingsDialog.open();
        else if (action === "quit")
            root.requestQuit();
    }
    readonly property bool revealed: !!store.detail?.content?.fields?.passwordRevealed
    readonly property bool selectedEntryActionsEnabled: !root.keysMode && !store.controller.locked && !editor.opened && !editor.waitingForEditor && !root.mutationsBlocked && !store.controller.detailBusy && !!store.selected
    readonly property var selectedDetailForActions: store.selected && store.detail && store.detail.id === store.selected.id && !store.controller.detailBusy ? store.detail : null
    readonly property bool selectedDetailCopyActionsEnabled: root.selectedEntryActionsEnabled && !store.controller.detailBusy && !!root.selectedDetailForActions && !store.selected.trashed
    readonly property string scopeTitle: keysMode ? (keys.scope === "own" ? KI18n.i18nc("@title key scope", "My Identities") : keys.scope === "contacts" ? KI18n.i18nc("@title key scope", "People") : KI18n.i18nc("@title key scope", "All Keys")) : store.listScope === "all" ? KI18n.i18nc("@title vault scope", "All Items") : store.listScope === "favorites" ? KI18n.i18nc("@title vault scope", "Favorites") : store.listScope === "trash" ? KI18n.i18nc("@title vault scope", "Trash") : store.folderName(store.listScope)
    Component.onCompleted: {
        deviceController.startResumeOwner();
        store.controller.loadStore();
        keys.controller.refreshKeys();
        shell.setTrayLocked(store.controller.locked);
        if (shell.launchAction)
            launchActionTimer.run(shell.launchAction);
        if (shell.launchBackup.toString())
            Qt.callLater(function () {
                backupWindow.openForRestoreFile(shell.launchBackup);
            });
    }
    onClosing: function (close) {
        if (root.allowClose)
            return;
        // Closing hides to the tray; state stays in memory and the idle lock still applies.
        if (root.hasTraySurface && shell.closeToTray) {
            close.accepted = false;
            hide();
        } else if (root.readyToQuit()) {
            root.finishQuit();
        } else {
            close.accepted = false;
        }
    }
    Timer {
        id: closeMessageTimer
        interval: 5000
        onTriggered: root.closeMessage = ""
    }
    Kirigami.InlineMessage {
        z: 1000
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - Kirigami.Units.largeSpacing * 2, Kirigami.Units.gridUnit * 40)
        visible: !!root.closeMessage
        type: Kirigami.MessageType.Warning
        text: root.closeMessage
    }
    Connections {
        target: store
        function onQueryChanged() {
            if (!root.keysMode && search.text !== store.query)
                search.text = store.query;
        }
    }
    Connections {
        target: keys
        function onQueryChanged() {
            if (root.keysMode && search.text !== keys.query)
                search.text = keys.query;
        }
    }
    Connections {
        target: shell
        function onFileManagerFailed() {
            root.notify(KI18n.i18n("The backup folder could not be opened."), "error");
        }
        function onTrayActionRequested(action) {
            root.handleTrayAction(action);
        }
        function onBusActionRequested(action, argument) {
            root.handleBusAction(action, argument);
        }
    }
    Connections {
        target: store.controller
        function onLockedChanged() {
            shell.setTrayLocked(store.controller.locked);
            if (store.controller.locked) {
                console.info("Key transfer cancel from vault locked");
                deviceController.cancelSyntheticKeyTransfer();
            } else {
                root.continueSetup();
                if (!root.keysMode)
                    store.controller.selectEntry(store.selectedId);
                if (root.afterUnlock !== Window.AutomaticVisibility)
                    root.visibility = root.afterUnlock;
                root.afterUnlock = Window.AutomaticVisibility;
            }
        }
        function onUnlockingChanged() {
            Qt.callLater(root.settleUnlockForBus);
        }
        function onPassphraseKept() {
            root.notify(KI18n.i18n("One of your keys is still unlocked in GnuPG. KryptoPass will try to lock it again."), "error", 10000);
        }
        function onClipboardRequested(value) {
            const copied = secureClipboard.copySensitive(value);
            if (copied)
                root.notify(KI18n.i18n("Copied to clipboard"), "success");
        }
        function onOperationSucceeded() {
            const operation = root.pendingOperation;
            const operationId = root.pendingOperationId;
            root.pendingOperation = "";
            root.pendingOperationId = "";
            if (operation === "restore") {
                store.scope = "all";
                store.query = "";
                if (store.selectedId !== operationId)
                    store.selectedId = operationId;
                else if (operationId)
                    store.controller.selectEntry(operationId);
            }
        }
        function onOperationFailed() {
            if (store.controller.busy)
                return;
            if (root.pendingSensitiveAction === "switch")
                root.cancelSensitiveTransition();
            root.failPendingOperation();
        }
        function onVaultLocked() {
            root.cancelSensitiveTransition();
            root.pendingOperation = "";
            root.pendingOperationId = "";
            secureClipboard.clearOwned();
            importWindow.clearSensitiveState();
            setupImport.interrupt();
            editor.closeAndClear();
            if (folderEditor.opened)
                folderEditor.clearAndClose();
            passwordHistory.close();
            if (passwordGenerator.opened)
                passwordGenerator.close();
        }
        function onVaultActivated() {
            root.keysMode = false;
            store.scope = "all";
            store.query = "";
            store.selectedId = "";
            search.text = "";
        }
    }

    Backend.SensitiveClipboard {
        id: secureClipboard
        objectName: "sensitiveClipboard"
    }

    ToastHost {
        id: toastHost
        overlayItem: Controls.Overlay.overlay
    }

    // Runs the launcher action once the vault is open; gives up after a minute locked.
    Timer {
        id: launchActionTimer
        property int ticks: 0
        property string action: ""
        function run(requested: string) {
            action = requested;
            ticks = 0;
            restart();
        }
        interval: 250
        repeat: true
        onTriggered: {
            if (store.controller.locked || store.controller.busy) {
                if (++ticks >= 240)
                    stop();
                return;
            }
            stop();
            if (action === "newEntry")
                newEntry.trigger();
            else if (action === "find")
                findAction.trigger();
        }
    }
    DesktopAction {
        id: newEntry
        controller: shell
        actionId: "newEntry"
        enabled: !root.keysMode && !root.mutationsBlocked && !store.controller.locked
        onTriggered: editor.openEntry(null)
    }
    DesktopAction {
        id: editEntry
        controller: shell
        actionId: "editEntry"
        enabled: !root.keysMode && !store.controller.locked && !editor.opened && !editor.waitingForEditor && !root.mutationsBlocked && !store.controller.detailBusy && !!store.selected && !store.selected.trashed
        onTriggered: editor.openEntry(store.selected)
    }
    DesktopAction {
        id: trashEntry
        controller: shell
        actionId: "trashEntry"
        enabled: !root.keysMode && !store.controller.locked && !editor.opened && !editor.waitingForEditor && !root.mutationsBlocked && !store.controller.detailBusy && !!store.selected && !store.selected.trashed
        onTriggered: {
            root.beginOperation("trash", store.selectedId);
            store.updateEntry(store.selectedId, {
                trashed: true
            });
        }
    }
    DesktopAction {
        id: newFolder
        controller: shell
        actionId: "newFolder"
        enabled: !root.keysMode && !store.controller.locked && !editor.opened && !root.mutationsBlocked
        onTriggered: folderEditor.openFolder(false)
    }
    DesktopAction {
        id: refreshView
        controller: shell
        actionId: "refreshKeys"
        text: root.keysMode ? KI18n.i18nc("@action", "Reload Keyring") : KI18n.i18nc("@action", "Reload Vault")
        enabled: root.keysMode ? (!keys.controller.busy && !keys.controller.operationBusy) : (!store.controller.locked && !store.controller.busy && !root.mutationsBlocked)
        onTriggered: {
            if (root.keysMode)
                keys.controller.refreshKeys();
            else if (!store.controller.locked)
                store.controller.loadStore();
        }
    }
    DesktopAction {
        id: createKey
        controller: shell
        actionId: "createKey"
        enabled: root.keysMode && !keys.controller.busy && !keys.controller.operationBusy
        onTriggered: addIdentity.start()
    }
    DesktopAction {
        id: importKey
        controller: shell
        actionId: "importKey"
        enabled: root.keysMode && !keys.controller.busy && !keys.controller.operationBusy
        onTriggered: mainKeyOperationDialog.openFor("import")
    }
    DesktopAction {
        id: importVaultAction
        controller: shell
        actionId: "importVault"
        enabled: !root.mutationsBlocked && !store.controller.setupRequired && !store.controller.locked
        onTriggered: importWindow.prepare()
    }
    DesktopAction {
        id: exportBackupAction
        controller: shell
        actionId: "exportBackup"
        enabled: !root.mutationsBlocked && !store.controller.setupRequired && !store.controller.locked
        onTriggered: backupWindow.openForExport()
    }
    DesktopAction {
        id: restoreBackupAction
        controller: shell
        actionId: "restoreBackup"
        enabled: !root.mutationsBlocked
        onTriggered: backupWindow.openForRestore()
    }
    DesktopAction {
        id: showBackupInFolderAction
        controller: shell
        actionId: "showBackupInFolder"
        property url path: ""
        enabled: !root.viewsLocked && !!path.toString()
        onTriggered: shell.showInFolder(path)
    }
    DesktopAction {
        id: copyFingerprint
        controller: shell
        actionId: "copyFingerprint"
        enabled: root.keysMode && !!keys.selected && !keys.controller.busy && !keys.controller.operationBusy
        onTriggered: entryDetailPane.copySelectedFingerprint()
    }
    DesktopAction {
        id: moveEntryAction
        controller: shell
        actionId: "moveEntry"
        enabled: editEntry.enabled
        onTriggered: moveDialog.openMove()
    }
    DesktopAction {
        id: favoriteEntryAction
        controller: shell
        actionId: "toggleFavorite"
        checkable: true
        checked: !!store.selected?.favorite
        enabled: root.selectedEntryActionsEnabled && !store.selected.trashed
        onTriggered: {
            if (!root.selectedEntryActionsEnabled || !store.selected || store.selected.trashed) {
                root.syncFavoriteActionCheck();
                return;
            }
            root.beginOperation("favorite", store.selectedId);
            store.updateEntry(store.selectedId, {
                favorite: !store.selected.favorite
            });
            root.syncFavoriteActionCheck();
        }
    }
    DesktopAction {
        id: restoreEntryAction
        controller: shell
        actionId: "restoreEntry"
        enabled: root.selectedEntryActionsEnabled && store.selected.trashed
        onTriggered: {
            if (!root.selectedEntryActionsEnabled || !store.selected || !store.selected.trashed)
                return;
            root.beginOperation("restore", store.selectedId);
            store.updateEntry(store.selectedId, {
                trashed: false
            });
        }
    }
    DesktopAction {
        id: deleteEntryAction
        controller: shell
        actionId: "deleteEntry"
        enabled: root.selectedEntryActionsEnabled && store.selected.trashed
        onTriggered: {
            if (root.selectedEntryActionsEnabled && store.selected?.trashed)
                deleteEntryDialog.openForSelected();
        }
    }
    DesktopAction {
        id: copyUsername
        controller: shell
        actionId: "copyUsername"
        enabled: root.selectedDetailCopyActionsEnabled && root.selectedDetailForActions.content?.kind === "login" && !!root.selectedDetailForActions.content?.fields?.username
        onTriggered: store.controller.copyUsername()
    }
    DesktopAction {
        id: copyPassword
        controller: shell
        actionId: "copyPassword"
        enabled: root.selectedDetailCopyActionsEnabled && root.selectedDetailForActions.content?.kind === "login"
        onTriggered: store.controller.copyPassword()
    }
    DesktopAction {
        id: copyTotp
        controller: shell
        actionId: "copyTotp"
        enabled: root.selectedDetailCopyActionsEnabled && (root.selectedDetailForActions.content?.kind === "login" || root.selectedDetailForActions.content?.kind === "totp") && !!root.selectedDetailForActions.content?.fields?.totp?.currentCode
        onTriggered: store.controller.copyTotp(false)
    }
    DesktopAction {
        id: lockVaultAction
        controller: shell
        actionId: "lockVault"
        text: store.controller.locked ? KI18n.i18nc("@action", "Unlock Vault") : KI18n.i18nc("@action", "Lock Vault")
        icon.name: store.controller.locked ? "object-unlocked" : "object-locked"
        enabled: !root.sensitiveTransitionBlocked
        onTriggered: root.requestLock()
    }
    DesktopAction {
        id: showVaultAction
        controller: shell
        actionId: "showVault"
        checkable: true
        checked: !root.keysMode
        enabled: !root.mutationsBlocked
        onTriggered: {
            root.selectSection(false);
            root.syncSectionActionChecks();
        }
    }
    DesktopAction {
        id: showKeysAction
        controller: shell
        actionId: "showKeys"
        checkable: true
        checked: root.keysMode
        enabled: !root.mutationsBlocked
        onTriggered: {
            root.selectSection(true);
            root.syncSectionActionChecks();
        }
    }
    DesktopAction {
        id: showAllAction
        controller: shell
        actionId: "showAll"
        checkable: true
        checked: !root.keysMode && store.scope === "all"
        enabled: !root.mutationsBlocked
        onTriggered: {
            root.selectScope(false, "all");
            root.syncScopeActionChecks();
        }
    }
    DesktopAction {
        id: showFavoritesAction
        controller: shell
        actionId: "showFavorites"
        checkable: true
        checked: !root.keysMode && store.scope === "favorites"
        enabled: !root.mutationsBlocked
        onTriggered: {
            root.selectScope(false, "favorites");
            root.syncScopeActionChecks();
        }
    }
    DesktopAction {
        id: showTrashAction
        controller: shell
        actionId: "showTrash"
        checkable: true
        checked: !root.keysMode && store.scope === "trash"
        enabled: !root.mutationsBlocked
        onTriggered: {
            root.selectScope(false, "trash");
            root.syncScopeActionChecks();
        }
    }
    Controls.ActionGroup {
        id: sectionActionGroup
        exclusive: true
        actions: [showVaultAction, showKeysAction]
    }
    Controls.ActionGroup {
        id: scopeActionGroup
        exclusive: true
        actions: [showAllAction, showFavoritesAction, showTrashAction]
    }
    DesktopAction {
        id: showDevicesAction
        controller: shell
        actionId: "showDevices"
        enabled: !store.controller.locked
        onTriggered: devicesWindow.open()
    }
    DesktopAction {
        id: showGeneratedPasswordsAction
        controller: shell
        actionId: "showGeneratedPasswords"
        enabled: !store.controller.setupRequired && !store.controller.locked
        onTriggered: passwordHistory.openHistory(false)
    }
    function folderEditable(folderId) {
        return !root.keysMode && !root.mutationsBlocked && !store.controller.locked && !editor.opened && !folderEditor.opened && store.folders.some(folder => folder.id === folderId);
    }
    readonly property bool folderActionsEnabled: root.folderEditable(store.scope)
    DesktopAction {
        id: folderUp
        controller: shell
        actionId: "folderUp"
        enabled: root.folderActionsEnabled
        onTriggered: store.controller.stepFolder(store.scope, -1)
    }
    DesktopAction {
        id: folderDown
        controller: shell
        actionId: "folderDown"
        enabled: root.folderActionsEnabled
        onTriggered: store.controller.stepFolder(store.scope, 1)
    }
    DesktopAction {
        id: moveFolderAction
        controller: shell
        actionId: "moveFolder"
        enabled: root.folderActionsEnabled
        onTriggered: folderMoveDialog.prepare(store.scope)
    }
    DesktopAction {
        id: findAction
        controller: shell
        actionId: "find"
        enabled: !editor.opened && !store.controller.locked
        onTriggered: {
            panes.showPane(1);
            Qt.callLater(function () {
                search.forceActiveFocus(Qt.ShortcutFocusReason);
                search.selectAll();
            });
        }
    }
    DesktopAction {
        id: quitAction
        controller: shell
        actionId: "quit"
        onTriggered: root.requestQuit()
    }
    DesktopAction {
        id: configureAppAction
        controller: shell
        actionId: "configureApp"
        onTriggered: settingsDialog.open()
    }
    DesktopAction {
        id: configureShortcutsAction
        controller: shell
        actionId: "configureShortcuts"
        onTriggered: shell.configureShortcuts()
    }
    DesktopAction {
        id: helpAction
        controller: shell
        actionId: "help"
        onTriggered: shell.showHandbook("")
    }
    DesktopAction {
        id: reportBugAction
        controller: shell
        actionId: "reportBug"
        onTriggered: {
            if (!shell.openBugReport())
                root.notify(KI18n.i18n("The bug tracker could not be opened."), "error");
        }
    }
    DesktopAction {
        id: aboutAppAction
        controller: shell
        actionId: "aboutApp"
        onTriggered: shell.showAboutApplicationDialog()
    }
    DesktopAction {
        id: aboutKdeAction
        controller: shell
        actionId: "aboutKde"
        onTriggered: shell.showAboutKdeDialog()
    }
    menuBar: Controls.MenuBar {
        // Onboarding is a single guided flow; the menus belong to the vault.
        visible: !store.controller.setupRequired
        Controls.Menu {
            title: KI18n.i18nc("@title:menu", "&File")
            Controls.MenuItem {
                action: newEntry
            }
            Controls.MenuItem {
                action: newFolder
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: refreshView
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: createKey
            }
            Controls.MenuItem {
                action: importKey
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: importVaultAction
            }
            Controls.MenuItem {
                action: exportBackupAction
            }
            Controls.MenuItem {
                action: restoreBackupAction
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: lockVaultAction
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: quitAction
            }
        }
        Controls.Menu {
            title: KI18n.i18nc("@title:menu", "&Edit")
            Controls.MenuItem {
                action: findAction
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: editEntry
            }
            Controls.MenuItem {
                action: moveEntryAction
            }
            Controls.MenuItem {
                action: trashEntry
            }
            Controls.MenuItem {
                action: favoriteEntryAction
            }
            Controls.MenuItem {
                action: restoreEntryAction
            }
            Controls.MenuItem {
                action: deleteEntryAction
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: copyUsername
            }
            Controls.MenuItem {
                action: copyPassword
            }
            Controls.MenuItem {
                action: copyTotp
            }
            Controls.MenuItem {
                action: copyFingerprint
            }
        }
        Controls.Menu {
            title: KI18n.i18nc("@title:menu", "&View")
            RadioMenuItem {
                action: showVaultAction
            }
            RadioMenuItem {
                action: showKeysAction
            }
            Controls.MenuSeparator {}
            RadioMenuItem {
                action: showAllAction
            }
            RadioMenuItem {
                action: showFavoritesAction
            }
            RadioMenuItem {
                action: showTrashAction
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: showGeneratedPasswordsAction
            }
        }
        Controls.Menu {
            title: KI18n.i18nc("@title:menu", "&Settings")
            Controls.MenuItem {
                action: configureAppAction
            }
            Controls.MenuItem {
                action: configureShortcutsAction
            }
            Controls.MenuItem {
                action: showDevicesAction
            }
        }
        Controls.Menu {
            title: KI18n.i18nc("@title:menu", "&Help")
            Controls.MenuItem {
                action: helpAction
            }
            Controls.MenuItem {
                action: reportBugAction
            }
            Controls.MenuSeparator {}
            Controls.MenuItem {
                action: aboutAppAction
            }
            Controls.MenuItem {
                action: aboutKdeAction
            }
        }
    }
    readonly property real panelHeaderHeight: Math.max(Kirigami.Units.gridUnit * 2.8, toolbarSizeHint.implicitHeight + Kirigami.Units.largeSpacing * 2)
    Controls.ToolButton {
        id: toolbarSizeHint
        visible: false
        action: refreshView
    }

    MoveFolderDialog {
        id: folderMoveDialog
        storeAdapter: store
    }

    // Panes swallow clicks on their empty areas, so this sits above them to see the
    // press first. It only watches: the item under the pointer still gets the click.
    Item {
        anchors.fill: panes
        z: 1
        PointHandler {
            enabled: search.activeFocus
            onActiveChanged: {
                if (active && !search.contains(search.mapFromItem(parent, point.position)))
                    Qt.callLater(panes.releaseFocus, search);
            }
        }
    }
    AdaptivePanes {
        id: panes
        anchors.fill: parent
        // Covered by the first-run or lock screen: keep keyboard focus out of it too.
        enabled: !store.controller.setupRequired && !store.controller.locked
        navigationContent: SidebarPane {
            anchors.fill: parent
            focus: true
            showBackButton: panes.compact
            onBackRequested: panes.showPane(1)
            entryDraggingEnabled: !root.mutationsBlocked && !store.controller.locked && !editor.opened && !editor.waitingForEditor
            onFolderMoveRequested: function (folderId, parentId, beforeId) {
                if (root.mutationsBlocked || store.controller.locked || editor.opened || editor.waitingForEditor)
                    return;
                root.beginOperation("moveFolder", folderId);
                store.controller.moveFolder(folderId, parentId, beforeId);
            }
            onEntryMoveRequested: function (entryId, folderId) {
                if (root.mutationsBlocked || store.controller.locked || editor.opened || editor.waitingForEditor)
                    return;
                root.beginOperation("move", entryId);
                store.updateEntry(entryId, {
                    folder: folderId
                });
            }
            keysMode: root.keysMode
            activeStore: root.activeStore
            storeAdapter: store
            headerHeight: root.panelHeaderHeight
            newFolderAction: newFolder
            onSectionSelectionRequested: function (showKeys) {
                root.selectSection(showKeys);
            }
            onScopeSelectionRequested: function (scopeId) {
                root.selectScope(root.keysMode, scopeId);
            }
            onFolderStepRequested: function (folderId, delta) {
                if (!root.folderEditable(folderId))
                    return;
                store.controller.stepFolder(folderId, delta);
            }
            onFolderMoveDialogRequested: function (folderId) {
                if (!root.folderEditable(folderId))
                    return;
                folderMoveDialog.prepare(folderId);
            }
            onRenameFolderRequested: folderId => {
                if (!root.mutationsBlocked && !store.controller.locked)
                    editor.guardNavigation(function () {
                        folderEditor.openFolder(true, folderId);
                    });
            }
            onDeleteFolderRequested: folderId => {
                if (!root.mutationsBlocked && !store.controller.locked)
                    editor.guardNavigation(function () {
                        deleteFolderDialog.openFor(folderId);
                    });
            }
        }
        headerContent: ColumnLayout {
            width: parent.width
            spacing: 0
            PanelHeader {
                Layout.fillWidth: true
                headerHeight: root.panelHeaderHeight
                contentItem: RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button", "Show Navigation")
                        icon.name: "sidebar-expand"
                        onClicked: panes.showPane(0)
                        visible: panes.compact && panes.currentPane === 1
                        display: Controls.AbstractButton.IconOnly
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button", "Back to List")
                        icon.name: "go-previous"
                        onClicked: panes.showPane(1)
                        visible: panes.compact && panes.currentPane === 2
                        display: Controls.AbstractButton.IconOnly
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    ScopedSearchField {
                        id: search
                        enabled: !editor.opened
                        Layout.fillWidth: true
                        Layout.maximumWidth: Kirigami.Units.gridUnit * 32
                        // Keys keep their own scopes, so the folder selector only drives the vault.
                        // The trash is always searched on its own.
                        showScope: !root.keysMode && store.scope !== "trash"
                        folderRows: root.keysMode ? [] : store.folderRows
                        scopeId: root.keysMode ? "all" : store.searchScope
                        placeholderText: root.keysMode ? KI18n.i18nc("@info:placeholder", "Search name, email or fingerprint…") : store.scope === "trash" ? KI18n.i18nc("@info:placeholder", "Search the trash…") : store.searchScope === "favorites" ? KI18n.i18nc("@info:placeholder", "Search your favorites…") : store.searchScope === "all" ? KI18n.i18nc("@info:placeholder", "Search the whole vault…") : KI18n.i18nc("@info:placeholder %1 is a folder", "Search in “%1”…", store.folderName(store.searchScope))
                        shortcutHint: findAction.sequences[0] || ""
                        onTextChanged: root.activeStore.query = text
                        onScopeSelected: function (folderId) {
                            store.searchScope = folderId;
                            search.forceActiveFocus();
                        }
                        // Escape clears a query first, then hands focus to the list, so the caret
                        // does not stay parked in the field with nothing to type.
                        Keys.onEscapePressed: function (event) {
                            if (search.text.length > 0)
                                search.clear();
                            else
                                panes.showPane(1);
                            event.accepted = true;
                        }
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button", "Show Details")
                        icon.name: "view-preview"
                        onClicked: panes.showPane(2)
                        visible: panes.compact && panes.currentPane === 1
                        display: Controls.AbstractButton.IconOnly
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                    Controls.ToolButton {
                        action: newEntry
                        visible: !root.keysMode
                        display: panes.compact ? Controls.AbstractButton.IconOnly : Controls.AbstractButton.TextBesideIcon
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                    Controls.ToolButton {
                        action: refreshView
                        visible: root.keysMode
                        display: panes.compact ? Controls.AbstractButton.IconOnly : Controls.AbstractButton.TextBesideIcon
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                    Controls.ToolButton {
                        action: createKey
                        visible: root.keysMode
                        display: panes.compact ? Controls.AbstractButton.IconOnly : Controls.AbstractButton.TextBesideIcon
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                    Controls.ToolButton {
                        action: importKey
                        visible: root.keysMode
                        display: panes.compact ? Controls.AbstractButton.IconOnly : Controls.AbstractButton.TextBesideIcon
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                    Controls.ToolButton {
                        action: lockVaultAction
                        display: Controls.AbstractButton.IconOnly
                        Accessible.name: text
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                        Controls.ToolTip.delay: Kirigami.Units.toolTipDelay
                    }
                    Controls.BusyIndicator {
                        visible: root.keysMode && (keys.controller.busy || keys.controller.operationBusy)
                        running: visible
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: width
                        Accessible.name: keys.controller.operationBusy ? KI18n.i18n("Processing OpenPGP operation") : KI18n.i18n("Updating GnuPG keys")
                    }
                }
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: root.keysMode && !!keys.controller.loadError && !keyErrorDialog.opened
                position: Kirigami.InlineMessage.Position.Header
                type: Kirigami.MessageType.Error
                text: KI18n.i18n("The GnuPG keys could not be loaded.")
                actions: [
                    Kirigami.Action {
                        text: KI18n.i18nc("@action:button", "Retry")
                        icon.name: "view-refresh"
                        enabled: refreshView.enabled
                        onTriggered: keys.controller.refreshKeys()
                    },
                    Kirigami.Action {
                        text: KI18n.i18nc("@action:button", "View Details…")
                        icon.name: "dialog-information"
                        onTriggered: keyErrorDialog.open()
                    }
                ]
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !!secureClipboard.errorMessage
                position: Kirigami.InlineMessage.Position.Header
                type: Kirigami.MessageType.Error
                text: secureClipboard.errorMessage
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !!store.controller.errorMessage && !root.localStoreErrorVisible && !root.closeMessage
                position: Kirigami.InlineMessage.Position.Header
                type: Kirigami.MessageType.Error
                text: store.controller.errorMessage
                actions: [
                    Kirigami.Action {
                        text: KI18n.i18nc("@action:button", "Retry")
                        icon.name: "view-refresh"
                        enabled: !root.storeOperationBusy
                        onTriggered: {
                            if (store.selectedId && !store.controller.locked)
                                store.controller.selectEntry(store.selectedId);
                            else
                                store.controller.loadStore();
                        }
                    }
                ]
            }
        }
        listContent: EntryListPane {
            id: entryListPane
            anchors.fill: parent
            focus: true
            onDetailRequested: panes.showPane(2)
            onScopeRequested: scopeId => root.selectScope(false, scopeId)
            recoverableCount: Math.max(0, devicesWindow.recoverableCount)
            newlyDeleted: root.newlyDeleted
            onNewlyDeletedSeen: root.newlyDeleted = 0
            onDeletedElsewhereRequested: {
                root.newlyDeleted = 0;
                deletedElsewhereDialog.open();
            }
            contextMenuEnabled: !editor.opened && !root.mutationsBlocked
            entryDraggingEnabled: !root.keysMode && !root.mutationsBlocked && !store.controller.locked && !editor.opened && !editor.waitingForEditor
            searchEnabled: search.enabled
            keysMode: root.keysMode
            activeStore: root.activeStore
            storeAdapter: store
            keyStore: keys
            scopeTitle: root.scopeTitle
            headerHeight: root.panelHeaderHeight
            newEntryAction: newEntry
            editAction: editEntry
            moveAction: moveEntryAction
            trashAction: trashEntry
            favoriteAction: favoriteEntryAction
            restoreAction: restoreEntryAction
            deleteAction: deleteEntryAction
            copyUsernameAction: copyUsername
            copyPasswordAction: copyPassword
            copyTotpAction: copyTotp
            copyFingerprintAction: copyFingerprint
            onSelectionRequested: function (entryId) {
                if (root.activeStore.selectedId === entryId)
                    return;
                editor.guardNavigation(function () {
                    root.activeStore.selectedId = entryId;
                });
            }
            onContextMenuRequested: function (entryId, x, y) {
                const requestKeysMode = root.keysMode;
                const requestStore = root.activeStore;
                if (root.mutationsBlocked || editor.opened || editor.waitingForEditor)
                    return;
                if (requestKeysMode ? (keys.controller.busy || keys.controller.operationBusy) : store.controller.locked)
                    return;
                editor.guardNavigation(function () {
                    if (root.mutationsBlocked || editor.opened || editor.waitingForEditor || root.keysMode !== requestKeysMode || root.activeStore !== requestStore)
                        return;
                    if (requestKeysMode ? (keys.controller.busy || keys.controller.operationBusy) : store.controller.locked)
                        return;
                    requestStore.selectedId = entryId;
                    if (requestStore.selectedId === entryId)
                        entryListPane.openContextMenu(entryId, x, y);
                });
            }
            onEntryOpenRequested: function (entry) {
                if (!root.mutationsBlocked)
                    editor.guardNavigation(function () {
                        store.selectedId = entry.id;
                        editor.openEntry(entry);
                    });
            }
        }
        detailContent: EntryDetailPane {
            id: entryDetailPane
            anchors.fill: parent
            focus: true
            editing: editor.opened
            listEmpty: store.visibleEntries.length === 0
            keysMode: root.keysMode
            storeAdapter: store
            keyStore: keys
            keyOperationDialog: mainKeyOperationDialog
            revealed: root.revealed
            headerHeight: root.panelHeaderHeight
            editAction: editEntry
            moveAction: moveEntryAction
            trashAction: trashEntry
            favoriteAction: favoriteEntryAction
            restoreAction: restoreEntryAction
            deleteAction: deleteEntryAction
            copyFingerprintAction: copyFingerprint
            onNotificationRequested: function (message) {
                root.notify(message, "success");
            }
            onFavoriteToggleRequested: favoriteEntryAction.trigger()
            onRestoreRequested: restoreEntryAction.trigger()
            onPermanentDeleteRequested: deleteEntryAction.trigger()
            onRevealToggleRequested: {
                store.controller.togglePassword();
            }
            onCopyUsernameRequested: copyUsername.trigger()
            onCopyPasswordRequested: copyPassword.trigger()
            onCopyTotpRequested: function (next) {
                if (next)
                    store.controller.copyTotp(true);
                else
                    copyTotp.trigger();
            }
            onRetryDetailRequested: store.controller.selectEntry(store.selectedId)
            onRelatedEntryOpenRequested: function (entry) {
                if (!root.mutationsBlocked)
                    editor.guardNavigation(function () {
                        root.navigateToRelatedEntry(entry);
                    });
            }
            onRelatedEntryTrashRequested: function (entry) {
                if (!root.mutationsBlocked)
                    editor.guardNavigation(function () {
                        root.navigateToRelatedEntry(entry);
                    });
            }
            onCreateRelatedEntryRequested: function (entry) {
                if (!root.mutationsBlocked && !store.controller.locked)
                    editor.guardNavigation(function () {
                        editor.openRelatedEntry(entry);
                    });
            }
        }
        footerContent: PanelFooter {
            width: parent.width
            headerHeight: root.panelHeaderHeight
            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Controls.Label {
                    Layout.maximumWidth: parent.width * 0.6
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: root.keysMode ? KI18n.i18np("%1 key", "%1 keys", keys.visibleEntries.length) + " · " + root.scopeTitle : KI18n.i18np("%1 item", "%1 items", store.visibleEntries.length) + " · " + root.scopeTitle
                }
                Item {
                    Layout.fillWidth: true
                }
                // The vault's message and the Sync with phones, in one KDE-style indicator.
                SyncStatusBadge {
                    model: syncStatus
                    detailsOpen: syncPopover.opened
                    onActivated: syncPopover.opened ? syncPopover.close() : syncPopover.open()
                    // Opens above the indicator: a compact status, not the devices window.
                    SyncStatusPopover {
                        id: syncPopover
                        model: syncStatus
                        onOpenDevices: function (deviceId) {
                            syncPopover.close();
                            devicesWindow.open();
                            if (deviceId.length > 0)
                                devicesWindow.openDevice({
                                    "deviceId": deviceId
                                });
                        }
                    }
                }
            }
        }
    }
    FirstRunScreen {
        id: firstRun
        devicesHost: devicesWindow
        importer: importController
        anchors.fill: parent
        z: 11
        visible: store.controller.setupRequired
        keyStore: keys
        logo: shell.appLogo
        onRestoreRequested: backupWindow.openForRestore()
        onHandbookRequested: section => shell.showHandbook(section)
        onSetupFinished: function (vaultKey) {
            root.applySection(false);
            store.controller.completeSetup(vaultKey);
            if (store.controller.setupRequired)
                return;
            setupImport.request = importRequest;
            root.syncDeviceWhenOpen = phoneId;
            root.continueSetup();
            if (!store.controller.setupRequired && store.controller.locked)
                root.requestLock();
        }
    }
    LockScreen {
        anchors.fill: parent
        z: 10
        visible: store.controller.locked && !store.controller.setupRequired
        unlockEnabled: lockVaultAction.enabled
        unlocking: store.controller.unlocking
        errorMessage: store.controller.errorMessage
        onUnlockRequested: root.requestLock()
    }
    SecretEditor {
        id: editor
        onOpenedChanged: {
            if (opened)
                panes.showPane(2);
        }
        parent: entryDetailPane.editorHost
        anchors.fill: parent
        storeAdapter: store
        keyStore: keys
        headerHeight: root.panelHeaderHeight
        focusedItem: root.activeFocusItem
        externalModalOpen: devicesWindow.opened || passwordGenerator.opened || passwordHistory.opened || folderEditor.opened || moveDialog.opened || folderMoveDialog.opened || deleteEntryDialog.opened || deletedElsewhereDialog.opened || deleteFolderDialog.opened || mainKeyOperationDialog.opened || keyErrorDialog.opened || backupWindow.opened || importWindow.opened
        onSaveRequested: function (draftJson) {
            store.controller.saveEntry(draftJson);
        }
        onGeneratePasswordRequested: addresses => passwordGenerator.openGenerator(addresses, editor.entryId)
        onWindowCloseApproved: {
            root.approveWindowClose();
        }
        onNavigationCancelled: root.cancelSensitiveTransition()
    }
    FolderEditor {
        id: folderEditor
        transientParent: root
        storeAdapter: store
        onSaveRequested: function (folderId, name, parentId, icon, color) {
            store.saveFolder(folderId, name, parentId, icon, color);
        }
        onVaultLockApproved: root.continueSensitiveTransition()
        onVaultLockCancelled: root.cancelSensitiveTransition()
        onVaultSwitchApproved: root.continueSensitiveTransition()
        onVaultSwitchCancelled: root.cancelSensitiveTransition()
    }
    MoveEntryDialog {
        id: moveDialog
        storeAdapter: store
        onMoveRequested: function (entryId, folderId) {
            root.beginOperation("move", entryId);
            store.updateEntry(entryId, {
                folder: folderId
            });
        }
    }
    DeleteFolderDialog {
        id: deleteFolderDialog
        storeAdapter: store
        onDeleteRequested: function (folderId, deleteContents) {
            root.beginOperation("removeFolder", folderId);
            store.removeFolder(folderId, deleteContents);
        }
    }
    DeleteEntryDialog {
        id: deleteEntryDialog
        storeAdapter: store
        onDeleteRequested: function (entryId) {
            root.beginOperation("removeEntry", entryId);
            store.removeEntry(entryId);
        }
    }
    DeletedElsewhereDialog {
        id: deletedElsewhereDialog
        storeAdapter: store
        deviceNameFor: deviceId => devicesWindow.deviceNameById(deviceId)
    }
    GeneratorWindow {
        id: passwordGenerator
        transientParent: root
        onGenerated: value => editor.applyGeneratedPassword(value)
        onHistoryRequested: passwordHistory.openHistory(false)
    }
    PasswordHistoryWindow {
        id: passwordHistory
        transientParent: passwordGenerator.opened ? passwordGenerator : root
        storeAdapter: store
        clipboard: secureClipboard
        onSavedTo: root.reloadVault()
        onOpenRequested: item => root.openItem(item)
        onCreateRequested: password => {
            passwordGenerator.close();
            root.applySection(false);
            editor.openWithPassword(password);
        }
    }
    SettingsDialog {
        id: settingsDialog
        shellController: shell
        clipboard: secureClipboard
        krunnerSettings: krunnerSettingsController
        browsers: browsersController
    }
    Backend.ImportController {
        id: importController
    }
    SetupImport {
        id: setupImport
        controller: importController
        vaultReady: !store.controller.setupRequired && !store.controller.locked && !store.controller.busy
        vaultKey: store.controller.primaryKey
        onFinished: function (request) {
            const added = KI18n.i18np("%1 item imported.", "%1 items imported.", request.items);
            root.notify(added + " " + KI18n.i18n("Delete the exported file: it has all your passwords."), "success", 15000);
        }
        onFailed: request => importWindow.prepareWith(request.importerId, request.url)
    }
    ImportWindow {
        id: importWindow
        transientParent: root
        controller: importController
        keyStore: keys
        primaryKey: store.controller.primaryKey
        vaultLocked: store.controller.locked
        onImported: store.controller.loadStore()
    }
    BackupWindow {
        id: backupWindow
        transientParent: root
        keyStore: keys
        primaryKey: store.controller.primaryKey
        hasVault: !store.controller.setupRequired
        itemCount: store.count("all")
        onExported: function (path, warning) {
            showBackupInFolderAction.path = path;
            root.notify(warning || KI18n.i18n("Backup saved"), warning ? "warning" : "success", warning ? 0 : 8000, showBackupInFolderAction);
        }
        onOpenVaultRequested: function (path) {
            Qt.callLater(function () {
                root.requestActiveVault(path);
            });
        }
    }
    IdentityAddDialog {
        id: addIdentity
        keyStore: keys
        operationDialog: mainKeyOperationDialog
    }

    KeyOperationDialog {
        id: mainKeyOperationDialog
        keyStore: keys
    }
    KeyErrorDialog {
        id: keyErrorDialog
        controller: keys.controller
    }
}
