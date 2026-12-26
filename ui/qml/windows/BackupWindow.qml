pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami
import org.kryptopass.desktop
import org.kryptopass.desktop as Backend
import org.kde.ki18n

Controls.ApplicationWindow {
    id: dialog
    required property KeyStore keyStore
    /// Vault primary key, preselected when it can still encrypt.
    property string primaryKey: ""
    property bool hasVault: false
    /// Items shown as what the backup keeps.
    property int itemCount: 0
    readonly property bool opened: visible
    readonly property bool busy: backend.busy || keyStore.controller.operationBusy
    property bool exportMode: true
    property url inputPath: ""
    property bool keysExpanded: false
    property var selectedFingerprints: []
    readonly property var availableKeys: keyStore.entries.filter(key => key.statusCode === "valid" && key.canEncrypt)
    readonly property var selectedKeys: availableKeys.filter(key => selectedFingerprints.includes(key.id))
    readonly property var selectedPrivateKeys: selectedKeys.filter(key => key.hasSecret)
    readonly property bool eligibleSelection: selectedFingerprints.length > 0 && selectedFingerprints.every(fingerprint => availableKeys.some(key => key.id === fingerprint))
    readonly property bool ready: exportMode ? eligibleSelection : restoreState === "ready"
    /// What the header of the chosen backup says; null while it is being read.
    property var inspection: null
    property int inspectionRequest: 0
    /// Key IDs of the encryption subkeys whose private part is on this computer.
    readonly property var localKeyIds: keyStore.entries.filter(key => key.hasSecret).reduce((parts, key) => parts.concat(key.subkeys), []).filter(part => part.canEncrypt && part.location !== "public").map(part => keyIdOf(part.fingerprint))
    readonly property string restoreState: {
        if (!inputPath.toString())
            return "empty";
        if (!inspection)
            return "checking";
        if (inspection.state === "unreadable" || inspection.state === "notEncrypted")
            return inspection.state;
        // When the recipients are not known, only trying to open it can tell.
        if (inspection.state === "unknown" || inspection.hidden || keyDetected)
            return "ready";
        return keyStore.controller.busy ? "checking" : "missingKey";
    }
    readonly property bool keyDetected: !!inspection && (inspection.recipients || []).some(id => localKeyIds.includes(id))
    readonly property real exportMargin: Kirigami.Units.largeSpacing * 2
    readonly property real cardPadding: Kirigami.Units.largeSpacing * 1.5
    /// The page of the private key covers the export.
    readonly property bool privateKeyShown: pages.currentItem === privateKeyPage
    /// This window asked for the key operation in progress.
    property bool savingKey: false
    signal openVaultRequested(url path)
    /// `warning` is empty unless the disk did not confirm the write.
    signal exported(url path, string warning)

    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowCloseButtonHint
    modality: Qt.WindowModal
    width: Kirigami.Units.gridUnit * 30
    height: Kirigami.Units.gridUnit * 30
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 12
    title: privateKeyShown ? KI18n.i18nc("@title:window", "Save Private Key") : exportMode ? KI18n.i18nc("@title:window", "Export Backup") : KI18n.i18nc("@title:window", "Restore Backup")

    function prepare(exporting) {
        if (busy)
            return;
        if (visible && exportMode === exporting) {
            raise();
            requestActivate();
            return;
        }
        pages.pop(null, Controls.StackView.Immediate);
        toast.close();
        exportMode = exporting;
        inputPath = "";
        inspection = null;
        keysExpanded = false;
        const primary = availableKeys.find(key => key.id.toUpperCase() === primaryKey.toUpperCase());
        const ownKeys = availableKeys.filter(key => key.hasSecret);
        selectedFingerprints = primary ? [primary.id] : ownKeys.length === 1 ? [ownKeys[0].id] : [];
        if (exporting && selectedFingerprints.length === 0)
            keysExpanded = true;
        backend.clearError();
        width = Kirigami.Units.gridUnit * (exporting ? 33 : 30);
        height = exporting ? exportHeight() : Kirigami.Units.gridUnit * 30;
        if (!visible) {
            x = screen.virtualX + Math.round((screen.width - width) / 2);
            y = screen.virtualY + Math.round((screen.height - height) / 2);
        }
        show();
        raise();
        requestActivate();
    }
    /// The export has nothing to fill a tall window with, so the window fits it.
    function exportHeight() {
        const page = privateKeyShown ? privateKeyContent.implicitHeight : content.implicitHeight;
        return Math.min(screen.height * 0.85, Math.ceil(page + footer.implicitHeight));
    }
    function suggestedName() {
        return "KryptoPass_" + Qt.formatDate(new Date(), "yyyy-MM-dd") + ".kpb";
    }
    function toggleKey(id) {
        selectedFingerprints = selectedFingerprints.includes(id) ? selectedFingerprints.filter(fingerprint => fingerprint !== id) : selectedFingerprints.concat(id);
        backend.clearError();
    }
    function showPrivateKey() {
        keyStore.controller.clearOperationError();
        keyNotice.show(selectedPrivateKeys[0].id);
        pages.push(privateKeyPage);
        height = exportHeight();
    }
    function leavePrivateKey() {
        if (busy)
            return;
        pages.pop();
        height = exportHeight();
    }
    function choosePrivateKeyFile() {
        privateKeyDialog.selectedFile = privateKeyDialog.currentFolder + "/" + keyNotice.suggestedName();
        privateKeyDialog.open();
    }
    function openForExport() {
        prepare(true);
    }
    function openForRestore() {
        prepare(false);
    }
    function openForRestoreFile(path) {
        prepare(false);
        if (opened)
            chooseRestoreFile(path);
    }

    function displayPath(path) {
        return decodeURIComponent(path.toString().replace(/^file:\/\//, ""));
    }

    /// The 16 digits OpenPGP messages name a key by: the last of a v4
    /// fingerprint, the first of the longer ones.
    function keyIdOf(fingerprint) {
        const value = (fingerprint || "").toUpperCase();
        return value.length > 40 ? value.slice(0, 16) : value.slice(-16);
    }

    function missingKeyText() {
        const ids = inspection?.recipients || [];
        const names = ids.slice(0, 3).map(id => keyStore.wording.shortId(id)).join(", ");
        return ids.length > 1 ? KI18n.i18nc("@info %1 is a list of key IDs", "To open this backup you need to import one of its private keys (%1).", names) : KI18n.i18nc("@info %1 is a key ID", "To open this backup you need to import its private key (%1).", names);
    }

    function fileName(path) {
        const parts = displayPath(path).split("/");
        return parts[parts.length - 1];
    }

    function keyName(key) {
        return (key.title || key.email) + (key.hasSecret ? KI18n.i18nc("@label suffix after a key name", " (your key)") : "");
    }

    function chooseRestoreFile(url) {
        if (busy)
            return;
        inputPath = url;
        inspection = null;
        backend.clearError();
        backend.inspectBackup(inputPath, ++inspectionRequest);
    }

    /// First local file of a drop. On Wayland, Qt can hand back the portal
    /// transfer key as if it were the URL when the portal fails, so only
    /// file: URLs count, and the KDE/Mozilla lists (not routed through the
    /// portal) are read too.
    function droppedFileUrl(event) {
        const isFile = value => /^file:\/\//i.test(value);
        const fromList = text => (text || "").split(/\r?\n/).map(line => line.replace(/\0/g, "").trim()).find(line => isFile(line)) || "";
        for (const url of event.urls || []) {
            if (isFile(url.toString()))
                return url.toString();
        }
        for (const format of ["application/x-kde4-urilist", "text/x-moz-url", "text/uri-list"]) {
            if (!event.formats.includes(format))
                continue;
            const found = fromList(event.getDataAsString(format));
            if (found)
                return found;
        }
        return fromList(event.text);
    }

    function submit() {
        if (!ready || busy)
            return;
        if (exportMode) {
            destinationDialog.selectedFile = destinationDialog.currentFolder + "/" + suggestedName();
            destinationDialog.open();
        } else {
            backend.restoreManagedBackup(inputPath);
        }
    }

    onClosing: function (event) {
        if (busy)
            event.accepted = false;
    }
    onVisibleChanged: {
        if (!visible) {
            sourceDialog.close();
            destinationDialog.close();
            privateKeyDialog.close();
        }
    }

    Backend.BackupController {
        id: backend
        onBackupExported: function (path, durable) {
            dialog.close();
            dialog.exported(path, durable ? "" : backend.status);
        }
        onBackupInspected: function (request, result) {
            // A file chosen afterwards makes the older answer useless.
            if (request === dialog.inspectionRequest)
                dialog.inspection = JSON.parse(result);
        }
        onBackupRestored: function (path) {
            dialog.close();
            dialog.openVaultRequested(path);
        }
    }

    KeyOperationDialog {
        id: keyRecovery
        keyStore: dialog.keyStore
    }

    // Follows what appears or goes away, such as the list of keys.
    Connections {
        target: dialog.privateKeyShown ? privateKeyContent : content
        function onImplicitHeightChanged() {
            if (dialog.visible && dialog.exportMode)
                dialog.height = dialog.exportHeight();
        }
    }
    Connections {
        target: dialog.keyStore.controller
        enabled: dialog.savingKey
        function onOperationFinished(fingerprint, message) {
            dialog.savingKey = false;
            const warning = dialog.keyStore.controller.operationError;
            dialog.leavePrivateKey();
            toast.show(warning || message.trim(), warning ? "warning" : "success", 8000);
        }
        function onOperationFailed(message) {
            dialog.savingKey = false;
        }
    }
    ToastHost {
        id: toast
        overlayItem: dialog.Controls.Overlay.overlay
    }

    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: dialog.visible && !dialog.busy && !keyRecovery.opened && !sourceDialog.visible && !destinationDialog.visible && !privateKeyDialog.visible
        onActivated: dialog.privateKeyShown ? dialog.leavePrivateKey() : dialog.close()
    }

    Controls.StackView {
        id: pages
        anchors.fill: parent
        initialItem: scroll
    }

    Controls.ScrollView {
        id: privateKeyPage
        visible: false
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
            id: privateKeyContent
            width: privateKeyPage.availableWidth
            spacing: 0
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.margins: dialog.exportMargin
                Layout.bottomMargin: 0
                visible: !!text
                type: Kirigami.MessageType.Error
                text: dialog.privateKeyShown ? dialog.keyStore.controller.operationError : ""
            }
            PrivateKeyNotice {
                id: keyNotice
                Layout.fillWidth: true
                Layout.margins: dialog.exportMargin
                keyStore: dialog.keyStore
            }
        }
    }

    Controls.ScrollView {
        id: scroll
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
            id: content
            width: scroll.availableWidth
            height: Math.max(scroll.availableHeight, implicitHeight)
            spacing: Kirigami.Units.smallSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                visible: !!backend.errorMessage
                type: Kirigami.MessageType.Error
                text: backend.errorMessage
            }

            // Export: what is saved and who can open it.
            Controls.Label {
                Layout.fillWidth: true
                Layout.margins: dialog.exportMargin
                visible: dialog.exportMode
                text: KI18n.i18n("Save an encrypted copy of your vault. If you can, keep it on a USB drive or another computer.")
                wrapMode: Text.Wrap
            }
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: dialog.exportMargin
                Layout.rightMargin: dialog.exportMargin
                visible: dialog.exportMode
                implicitHeight: card.implicitHeight
                radius: Kirigami.Units.cornerRadius
                color: "transparent"
                border.width: 1
                border.color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
                ColumnLayout {
                    id: card
                    width: parent.width
                    spacing: 0
                    CardRow {
                        iconName: "object-locked-symbolic"
                        title: KI18n.i18nc("@label what the backup keeps", "Your whole vault")
                        detail: KI18n.i18np("%1 item", "%1 items", dialog.itemCount) + " · " + KI18n.i18nc("@info %1 is a file extension", "%1 file", ".kpb")
                    }
                    Kirigami.Separator {
                        Layout.fillWidth: true
                    }
                    CardRow {
                        id: keyRow
                        iconName: "view-certificate"
                        title: dialog.selectedKeys.map(key => dialog.keyName(key)).join(", ") || KI18n.i18n("Choose who can open the backup")
                        detail: {
                            const chosen = dialog.selectedKeys;
                            if (chosen.length > 1)
                                return KI18n.i18np("%1 key can open it", "%1 keys can open it", chosen.length);
                            if (chosen.length === 0)
                                return "";
                            return [dialog.keyStore.wording.shortId(chosen[0].id), dialog.keyStore.wording.algorithm(chosen[0].subkeys?.[0]?.algorithm)].filter(part => !!part).join(" · ");
                        }
                        Controls.Button {
                            visible: dialog.availableKeys.length > 0
                            text: dialog.keysExpanded ? KI18n.i18nc("@action:button", "Done") : KI18n.i18nc("@action:button", "Change…")
                            enabled: !dialog.busy && (!dialog.keysExpanded || dialog.eligibleSelection)
                            onClicked: dialog.keysExpanded = !dialog.keysExpanded
                        }
                    }
                    KeyChoiceList {
                        Layout.fillWidth: true
                        Layout.leftMargin: dialog.cardPadding
                        Layout.rightMargin: dialog.cardPadding
                        Layout.bottomMargin: dialog.cardPadding
                        visible: dialog.keysExpanded && dialog.availableKeys.length > 0
                        enabled: !dialog.busy
                        multiple: true
                        keys: dialog.availableKeys
                        wording: dialog.keyStore.wording
                        selectedIds: dialog.selectedFingerprints
                        onPicked: id => dialog.toggleKey(id)
                    }
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                Layout.margins: dialog.exportMargin
                visible: dialog.exportMode && dialog.availableKeys.length === 0
                text: dialog.keyStore.controller.busy ? KI18n.i18nc("@info:progress", "Looking for your keys…") : KI18n.i18n("There are no valid keys to encrypt with. Create or import a key from Keys and try again.")
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
            // Apart from the card above, which only lists what the backup keeps.
            Controls.AbstractButton {
                id: privateKeyRow
                Layout.fillWidth: true
                Layout.leftMargin: dialog.exportMargin
                Layout.rightMargin: dialog.exportMargin
                Layout.topMargin: Kirigami.Units.largeSpacing
                Layout.bottomMargin: dialog.exportMargin
                visible: dialog.exportMode && dialog.eligibleSelection && dialog.selectedPrivateKeys.length > 0
                enabled: !dialog.busy && !dialog.keyStore.controller.busy
                hoverEnabled: true
                padding: dialog.cardPadding
                text: KI18n.i18nc("@action:button", "Save Your Private Key Too")
                Accessible.name: text
                Accessible.description: privateKeyInfo.detail
                onClicked: dialog.showPrivateKey()
                background: Rectangle {
                    radius: Kirigami.Units.cornerRadius
                    color: Qt.alpha(Kirigami.Theme.textColor, privateKeyRow.down ? 0.12 : privateKeyRow.hovered ? 0.06 : 0)
                    border.width: 1
                    border.color: privateKeyRow.visualFocus ? Kirigami.Theme.focusColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
                }
                contentItem: CardRow {
                    id: privateKeyInfo
                    iconName: "qrc:/org/kryptopass/desktop/icons/key-symbolic.svg"
                    title: privateKeyRow.text
                    detail: KI18n.i18n("This backup does not include it; you will need it to restore on another computer.")
                    Kirigami.Icon {
                        source: "go-next-symbolic"
                        isMask: true
                        color: Kirigami.Theme.disabledTextColor
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: Kirigami.Units.iconSizes.small
                    }
                }
            }
            // Nobody here could open it: this one stays loud.
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.margins: dialog.exportMargin
                visible: dialog.exportMode && dialog.eligibleSelection && dialog.selectedPrivateKeys.length === 0
                type: Kirigami.MessageType.Warning
                text: KI18n.i18n("You do not have the private key of the chosen keys here. To restore, you will need to import it or use the computer where it is.")
            }

            // Restore: which file.
            DropArea {
                id: drop
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                Layout.topMargin: Kirigami.Units.largeSpacing
                Layout.bottomMargin: Kirigami.Units.smallSpacing
                // A chosen file is a card; another one can still be dropped on it.
                Layout.fillHeight: dialog.restoreState === "empty"
                implicitHeight: dialog.restoreState === "empty" ? emptyFile.implicitHeight + Kirigami.Units.gridUnit * 2 : chosenFile.implicitHeight + Kirigami.Units.largeSpacing * 4
                visible: !dialog.exportMode
                enabled: !dialog.busy
                onEntered: function (drag) {
                    drag.accepted = drag.hasUrls || drag.formats.includes("text/uri-list");
                    if (drag.accepted)
                        drag.acceptProposedAction();
                }
                onDropped: function (event) {
                    const url = dialog.droppedFileUrl(event);
                    console.info("Backup drop formats=" + event.formats.join(",") + " local=" + !!url);
                    if (!url) {
                        backend.clearError();
                        return;
                    }
                    event.acceptProposedAction();
                    dialog.chooseRestoreFile(url);
                }
                DropFrame {
                    anchors.fill: parent
                    visible: dialog.restoreState === "empty"
                    active: drop.containsDrag
                }
                Rectangle {
                    anchors.fill: parent
                    visible: dialog.restoreState !== "empty"
                    radius: Kirigami.Units.cornerRadius
                    color: drop.containsDrag ? Qt.alpha(Kirigami.Theme.highlightColor, 0.1) : "transparent"
                    border.width: 1
                    border.color: drop.containsDrag ? Kirigami.Theme.highlightColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
                }
                ColumnLayout {
                    id: emptyFile
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.gridUnit * 2
                    visible: !dialog.inputPath.toString()
                    spacing: Kirigami.Units.smallSpacing
                    Kirigami.Icon {
                        Layout.alignment: Qt.AlignHCenter
                        source: "document-revert"
                        implicitWidth: Kirigami.Units.iconSizes.large
                        implicitHeight: Kirigami.Units.iconSizes.large
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: KI18n.i18n("Drop your backup here")
                        wrapMode: Text.Wrap
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: KI18n.i18n("Supported files: .kpb, .gpg, .pgp")
                        wrapMode: Text.Wrap
                        color: Kirigami.Theme.disabledTextColor
                    }
                    Controls.Button {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        text: KI18n.i18nc("@action:button", "Browse…")
                        icon.name: "document-open"
                        enabled: drop.enabled
                        onClicked: sourceDialog.open()
                    }
                }
                RowLayout {
                    id: chosenFile
                    anchors.centerIn: parent
                    width: parent.width - Kirigami.Units.largeSpacing * 4
                    visible: !!dialog.inputPath.toString()
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "application-pgp-encrypted"
                        fallback: "text-x-generic"
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: Kirigami.Units.iconSizes.medium
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Controls.Label {
                            Layout.fillWidth: true
                            text: dialog.fileName(dialog.inputPath)
                            textFormat: Text.PlainText
                            font.weight: Font.DemiBold
                            elide: Text.ElideMiddle
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            text: dialog.inspection?.bytes !== undefined ? Qt.locale().formattedDataSize(dialog.inspection.bytes) : ""
                            textFormat: Text.PlainText
                            color: Kirigami.Theme.disabledTextColor
                        }
                        RowLayout {
                            Layout.topMargin: Kirigami.Units.smallSpacing
                            visible: dialog.keyDetected || dialog.restoreState === "checking"
                            spacing: Kirigami.Units.smallSpacing
                            Kirigami.Icon {
                                visible: dialog.keyDetected
                                source: "checkmark"
                                color: Kirigami.Theme.positiveTextColor
                                isMask: true
                                implicitWidth: Kirigami.Units.iconSizes.small
                                implicitHeight: Kirigami.Units.iconSizes.small
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                text: dialog.keyDetected ? KI18n.i18nc("@info backup status", "Key found · ready to restore") : KI18n.i18nc("@info:progress", "Checking the backup…")
                                color: dialog.keyDetected ? Kirigami.Theme.positiveTextColor : Kirigami.Theme.disabledTextColor
                                elide: Text.ElideRight
                            }
                        }
                    }
                    Controls.Button {
                        text: KI18n.i18nc("@action:button", "Change…")
                        icon.name: "document-open"
                        enabled: !dialog.busy
                        onClicked: sourceDialog.open()
                    }
                }
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                Layout.topMargin: Kirigami.Units.smallSpacing
                visible: !dialog.exportMode && dialog.restoreState === "missingKey"
                type: Kirigami.MessageType.Warning
                text: dialog.missingKeyText()
                actions: [
                    Kirigami.Action {
                        text: KI18n.i18nc("@action:button", "Import Private Key…")
                        icon.name: "view-certificate-import"
                        enabled: !dialog.busy && !dialog.keyStore.controller.busy
                        onTriggered: keyRecovery.openFor("import")
                    }
                ]
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                Layout.topMargin: Kirigami.Units.smallSpacing
                visible: !dialog.exportMode && (dialog.restoreState === "notEncrypted" || dialog.restoreState === "unreadable")
                type: Kirigami.MessageType.Error
                text: dialog.restoreState === "notEncrypted" ? KI18n.i18n("This file is not a KryptoPass backup. Choose another one.") : KI18n.i18n("This file cannot be read. Check that it is still there and choose it again.")
            }

            Controls.Label {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                Layout.topMargin: Kirigami.Units.smallSpacing
                visible: !dialog.exportMode
                text: dialog.hasVault ? KI18n.i18n("The backup is restored without overwriting the current vault.") : KI18n.i18n("A new vault will be created from this backup, and the system will ask for your passphrase to open it.")
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
            }
            Item {
                Layout.preferredHeight: dialog.exportMode ? 0 : Kirigami.Units.largeSpacing
                Layout.fillHeight: dialog.exportMode || dialog.restoreState !== "empty"
            }
        }
    }

    footer: PanelFooter {
        headerHeight: Kirigami.Units.gridUnit * 2.5
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            Controls.Button {
                visible: dialog.privateKeyShown
                text: KI18n.i18nc("@action:button", "Back")
                icon.name: "go-previous"
                enabled: !dialog.busy
                onClicked: dialog.leavePrivateKey()
            }
            Controls.BusyIndicator {
                running: backend.busy
                visible: running
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
                Accessible.name: backend.status
            }
            Controls.Label {
                visible: backend.busy
                text: backend.status
                textFormat: Text.PlainText
                color: Kirigami.Theme.disabledTextColor
                elide: Text.ElideRight
            }
            Item {
                Layout.fillWidth: true
            }
            Controls.Button {
                id: closeButton
                visible: !dialog.privateKeyShown
                text: KI18n.i18nc("@action:button", "Cancel")
                icon.name: "dialog-cancel"
                enabled: !dialog.busy
                onClicked: dialog.close()
            }
            AccentButton {
                Layout.preferredHeight: closeButton.implicitHeight
                visible: !dialog.privateKeyShown
                text: dialog.exportMode ? KI18n.i18nc("@action:button", "Save Backup…") : KI18n.i18nc("@action:button", "Restore and Open")
                icon.name: dialog.exportMode ? "document-save" : "document-revert"
                enabled: dialog.ready && !dialog.busy
                onClicked: dialog.submit()
            }
            AccentButton {
                Layout.preferredHeight: closeButton.implicitHeight
                visible: dialog.privateKeyShown
                text: KI18n.i18nc("@action:button", "Save Key…")
                icon.name: "document-save"
                enabled: keyNotice.understood && !dialog.busy && !dialog.keyStore.controller.busy
                onClicked: dialog.choosePrivateKeyFile()
            }
        }
    }

    Dialogs.FileDialog {
        id: sourceDialog
        title: KI18n.i18nc("@title:window", "Select Backup")
        fileMode: Dialogs.FileDialog.OpenFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
        nameFilters: [KI18n.i18n("Encrypted KryptoPass backup (*.kpb *.gpg *.pgp)"), KI18n.i18n("All files (*)")]
        onAccepted: dialog.chooseRestoreFile(selectedFile)
    }
    Dialogs.FileDialog {
        id: destinationDialog
        title: KI18n.i18nc("@title:window", "Save Backup")
        fileMode: Dialogs.FileDialog.SaveFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
        defaultSuffix: "kpb"
        nameFilters: [KI18n.i18n("Encrypted KryptoPass backup (*.kpb)")]
        onAccepted: {
            backend.clearError();
            backend.exportBackup(selectedFile, JSON.stringify(dialog.selectedFingerprints));
        }
    }
    Dialogs.FileDialog {
        id: privateKeyDialog
        title: KI18n.i18nc("@title:window", "Save Private Key")
        fileMode: Dialogs.FileDialog.SaveFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.DocumentsLocation)
        defaultSuffix: "gpg"
        nameFilters: [KI18n.i18n("OpenPGP files (*.asc *.gpg *.pgp *.key)"), KI18n.i18n("All files (*)")]
        onAccepted: {
            dialog.keyStore.controller.clearOperationError();
            dialog.savingKey = true;
            dialog.keyStore.controller.runOperation(JSON.stringify({
                action: "backupPrivate",
                fingerprint: keyNotice.fingerprint,
                path: selectedFile.toString()
            }));
        }
    }
}
