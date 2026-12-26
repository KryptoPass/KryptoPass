pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

Controls.ApplicationWindow {
    id: folderEditor
    objectName: "folderEditor"

    required property SecretStore storeAdapter
    property string folderId: ""
    property string selectedParentId: ""
    property string folderIcon: "folder"
    property string folderColor: "transparent"
    property string baselineJson: ""
    property string saveError: ""
    property bool pending: false
    property string sensitiveClearAction: ""
    readonly property bool opened: visible
    readonly property bool dirty: baselineJson !== JSON.stringify({
        id: folderId,
        name: folderNameField.text,
        parent: selectedParentId,
        icon: folderIcon,
        color: folderColor
    })
    readonly property bool canSave: !pending && !storeAdapter.controller.busy && folderNameField.text.trim().length > 0 && dirty

    signal saveRequested(string folderId, string name, string parentId, string icon, string color)
    signal vaultLockApproved
    signal vaultLockCancelled
    signal vaultSwitchApproved
    signal vaultSwitchCancelled

    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowCloseButtonHint
    modality: Qt.WindowModal
    width: Kirigami.Units.gridUnit * 23
    height: Kirigami.Units.gridUnit * 32
    minimumWidth: Kirigami.Units.gridUnit * 20
    minimumHeight: Kirigami.Units.gridUnit * 20
    // Just enough for everything to show without scrolling, if the screen allows it.
    readonly property real fittedHeight: Math.min(screen.height * 0.85, Math.ceil(basicsPane.implicitHeight + appearancePane.implicitHeight + footer.implicitHeight))
    onFittedHeightChanged: {
        if (visible)
            height = fittedHeight;
    }
    title: folderId ? KI18n.i18nc("@action:inmenu", "Edit Folder") : KI18n.i18nc("@title", "New Folder")

    function currentFolderDraft() {
        return {
            id: folderId,
            name: folderNameField.text,
            parent: selectedParentId,
            icon: folderIcon,
            color: folderColor
        };
    }

    /// `id` names the folder to edit; without it, the selected one.
    function openFolder(rename, id) {
        if (pending || storeAdapter.controller.busy)
            return;
        folderId = rename ? (id || storeAdapter.scope) : "";
        const existing = rename ? storeAdapter.folders.find(folder => folder.id === folderId) : null;
        folderNameField.text = existing ? existing.name : "";
        selectedParentId = existing ? existing.parent || "" : storeAdapter.folderRows.some(folder => folder.id === storeAdapter.scope) ? storeAdapter.scope : "";
        folderIcon = existing && existing.icon ? existing.icon : "folder";
        folderColor = existing && existing.color ? existing.color : "transparent";
        saveError = "";
        baselineJson = JSON.stringify(currentFolderDraft());
        if (!visible) {
            height = fittedHeight;
            x = screen.virtualX + Math.round((screen.width - width) / 2);
            y = screen.virtualY + Math.round((screen.height - height) / 2);
        }
        show();
        raise();
        requestActivate();
        Qt.callLater(folderNameField.forceActiveFocus);
    }

    function submit() {
        if (!canSave)
            return;
        pending = true;
        saveError = "";
        saveRequested(folderId, folderNameField.text.trim(), folderId ? "" : selectedParentId, folderIcon, folderColor);
    }

    function requestClose() {
        if (pending || storeAdapter.controller.busy)
            return;
        sensitiveClearAction = "";
        if (dirty)
            discardDialog.open();
        else
            clearAndClose();
    }

    function requestVaultLock() {
        requestSensitiveClear("lock");
    }

    function requestVaultSwitch() {
        requestSensitiveClear("switch");
    }

    function requestSensitiveClear(action) {
        if (pending || storeAdapter.controller.busy)
            return;
        sensitiveClearAction = action;
        if (dirty) {
            discardDialog.open();
        } else {
            clearAndClose();
            emitSensitiveClearApproved(action);
        }
    }

    function emitSensitiveClearApproved(action) {
        if (action === "lock")
            vaultLockApproved();
        else if (action === "switch")
            vaultSwitchApproved();
    }

    function emitSensitiveClearCancelled(action) {
        if (action === "lock")
            vaultLockCancelled();
        else if (action === "switch")
            vaultSwitchCancelled();
    }

    function clearAndClose() {
        pending = false;
        folderId = "";
        selectedParentId = "";
        folderIcon = "folder";
        folderColor = "transparent";
        folderNameField.text = "";
        baselineJson = "";
        saveError = "";
        close();
    }

    // The window manager's close button follows the same discard rules as Cancel.
    onClosing: function (event) {
        if (!baselineJson)
            return;
        event.accepted = false;
        requestClose();
    }

    Shortcut {
        sequences: [StandardKey.Cancel]
        context: Qt.WindowShortcut
        enabled: folderEditor.opened && !folderEditor.pending && !folderEditor.storeAdapter.controller.busy && !discardDialog.opened && !parentField.menuOpen
        onActivated: folderEditor.requestClose()
    }

    readonly property Connections controllerConnections: Connections {
        target: folderEditor.storeAdapter.controller

        function onFolderSaved(id) {
            if (!folderEditor.pending || (folderEditor.folderId && folderEditor.folderId !== id))
                return;
            folderEditor.clearAndClose();
        }

        function onOperationFailed() {
            if (!folderEditor.pending || folderEditor.storeAdapter.controller.busy)
                return;
            folderEditor.pending = false;
            folderEditor.saveError = folderEditor.storeAdapter.controller.errorMessage || KI18n.i18n("The folder could not be saved. Try again.");
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Controls.Pane {
            id: basicsPane
            Layout.fillWidth: true
            leftPadding: 20
            rightPadding: 20
            topPadding: 20
            bottomPadding: 20
            background: null

            contentItem: ColumnLayout {
                spacing: Style.spacing2xl

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: !!folderEditor.saveError
                    type: Kirigami.MessageType.Error
                    text: folderEditor.saveError
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Controls.Label {
                        text: KI18n.i18nc("@label", "Name")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Controls.TextField {
                            id: folderNameField
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            enabled: !folderEditor.pending && !folderEditor.storeAdapter.controller.busy
                            Accessible.name: KI18n.i18n("Folder name")
                            placeholderText: KI18n.i18n("Folder name")
                            onTextEdited: folderEditor.saveError = ""
                        }
                        FolderIcon {
                            Layout.preferredWidth: 40
                            Layout.preferredHeight: 40
                            Layout.alignment: Qt.AlignVCenter
                            iconName: folderEditor.folderIcon
                            colorValue: folderEditor.folderColor
                            monochrome: true
                            alwaysCircled: true
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: !folderEditor.folderId && folderEditor.storeAdapter.folderRows.length > 0
                    spacing: 8

                    Controls.Label {
                        text: KI18n.i18nc("@label:listbox parent folder", "Inside")
                    }
                    FolderPicker {
                        id: parentField
                        Layout.fillWidth: true
                        enabled: !folderEditor.pending && !folderEditor.storeAdapter.controller.busy
                        folderRows: folderEditor.storeAdapter.folderRows
                        selectedId: folderEditor.selectedParentId
                        emptyLabel: KI18n.i18nc("@item:inlistbox folder outside any other", "Top level")
                        accessibleLabel: KI18n.i18n("Parent folder")
                        onFolderSelected: function (folderId) {
                            folderEditor.selectedParentId = folderId;
                            folderEditor.saveError = "";
                        }
                    }
                }
            }
        }

        Controls.ScrollView {
            id: appearanceScroll
            objectName: "folderAppearanceScroll"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 0
            Layout.preferredHeight: Math.min(280, appearancePane.implicitHeight)
            contentWidth: availableWidth
            contentHeight: appearancePane.implicitHeight
            clip: true
            Controls.ScrollBar.horizontal.policy: Controls.ScrollBar.AlwaysOff

            Controls.Pane {
                id: appearancePane
                width: appearanceScroll.availableWidth
                leftPadding: 20
                rightPadding: 20
                topPadding: 0
                bottomPadding: 12
                background: null

                contentItem: FolderAppearancePicker {
                    id: folderAppearance
                    enabled: !folderEditor.pending && !folderEditor.storeAdapter.controller.busy
                    selectedIcon: folderEditor.folderIcon
                    selectedColor: folderEditor.folderColor
                    onRevealRequested: function (top, height) {
                        const flickable = appearanceScroll.contentItem as Flickable;
                        if (!flickable)
                            return;
                        if (top < flickable.contentY)
                            flickable.contentY = top;
                        else if (top + height > flickable.contentY + flickable.height)
                            flickable.contentY = Math.min(top + height - flickable.height, Math.max(0, flickable.contentHeight - flickable.height));
                    }
                    onIconSelected: function (iconName) {
                        folderEditor.folderIcon = iconName;
                        folderEditor.saveError = "";
                    }
                    onColorSelected: function (colorValue) {
                        folderEditor.folderColor = colorValue;
                        folderEditor.saveError = "";
                    }
                }
            }
        }
    }

    footer: PanelFooter {
        headerHeight: Kirigami.Units.gridUnit * 2.5
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            Controls.BusyIndicator {
                visible: folderEditor.pending
                running: visible
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
            }
            Item {
                Layout.fillWidth: true
            }
            Controls.Button {
                id: cancelButton
                text: KI18n.i18nc("@action:button", "Cancel")
                icon.name: "dialog-cancel"
                enabled: !folderEditor.pending && !folderEditor.storeAdapter.controller.busy
                onClicked: folderEditor.requestClose()
            }
            AccentButton {
                Layout.preferredHeight: cancelButton.implicitHeight
                text: folderEditor.pending ? KI18n.i18nc("@info:progress", "Saving…") : folderEditor.folderId ? KI18n.i18nc("@action:button", "Save") : KI18n.i18nc("@action:button", "Create Folder")
                icon.name: folderEditor.folderId ? "document-save" : "folder-new"
                enabled: folderEditor.canSave
                onClicked: folderEditor.submit()
            }
        }
    }

    Controls.Dialog {
        id: discardDialog
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: KI18n.i18nc("@title:window", "Discard Changes?")
        standardButtons: Controls.Dialog.Discard | Controls.Dialog.Cancel
        onDiscarded: {
            const action = folderEditor.sensitiveClearAction;
            folderEditor.sensitiveClearAction = "";
            discardDialog.close();
            folderEditor.clearAndClose();
            folderEditor.emitSensitiveClearApproved(action);
        }
        onRejected: {
            const action = folderEditor.sensitiveClearAction;
            folderEditor.sensitiveClearAction = "";
            folderEditor.emitSensitiveClearCancelled(action);
        }
        Controls.Label {
            width: Math.min(folderEditor.width - Kirigami.Units.largeSpacing * 4, Kirigami.Units.gridUnit * 28)
            text: KI18n.i18n("Unsaved changes will be lost.")
            wrapMode: Text.Wrap
        }
    }
}
