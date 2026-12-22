pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

Controls.ApplicationWindow {
    id: dialog
    objectName: "devicesWindow"
    required property var controller
    required property var keyStore
    // Desktop only exchanges changes with phones while its vault is unlocked.
    property bool vaultLocked: false
    readonly property bool opened: visible

    signal copyRequested(string code)

    property bool networkOptionsVisible: false
    property bool showInvitationCode: false
    property bool reconnectFlow: false
    property string selectedDeviceId: ""
    readonly property var selectedDevice: devices.find(device => String(device.deviceId) === selectedDeviceId) || null
    readonly property bool showingDetail: selectedDevice !== null
    readonly property var activeDevice: devices.find(device => String(device.deviceId) === controller.activeDeviceId) || null
    readonly property string activeDeviceName: activeDevice ? deviceName(activeDevice) : KI18n.i18n("another device")
    // The device whose setup screen (key and Sync) replaces its details.
    property string setupDeviceId: ""
    readonly property bool showingSetup: showingDetail && setupDeviceId === selectedDeviceId
    // This window asked for the invitation: the device that answers it goes to its setup.
    property bool pairingNew: false
    // An invitation nobody answered ends after a few minutes; while this window shows it, a new
    // one takes its place. One that ends sooner than this failed, and its error is shown instead.
    property int renewableAfter: 30000
    property double invitationShownAt: 0
    property string lastStatusCode: ""
    // Shows the invitation on opening, once, when there is nothing else to show.
    property bool autoInvite: false
    // The device the test key was sent to.
    property string keyTransferDeviceId: ""
    property string syncMessageDeviceId: ""
    property string aliasTargetId: ""
    property string aliasDraft: ""
    property string forgetTargetId: ""
    property string forgetTargetName: ""
    property bool resetRequested: false
    readonly property var snapshot: parseSnapshot(controller.devicesSnapshot)
    readonly property var devices: snapshot.devices
    readonly property var sasRows: parseSasRows(controller.sasEmojis)
    // Phone → Desktop vault-identity offer; opens its dialog while visible.
    readonly property var inboundTransfer: parseInboundTransfer(controller.inboundKeyTransfer)
    onInboundTransferChanged: {
        if (inboundTransfer.visible) {
            if (!inboundKeyDialog.opened)
                inboundKeyDialog.open();
        } else if (inboundKeyDialog.opened) {
            inboundKeyDialog.close();
        }
    }
    readonly property bool sasReady: sasRows.length === 7
    readonly property bool waitingForPeer: controller.bootstrap.length > 0 && controller.statusCode === "waiting_peer"
    readonly property bool comparing: controller.awaiting || controller.statusCode === "confirming"
    readonly property string statusHint: hintForStatus(controller.statusCode)
    readonly property bool statusIsProblem: ["expired", "rejected", "profile_error", "keystore_error", "authentication_error", "transport_error", "network_policy_blocked", "network_policy_changed", "sync_history_error"].includes(controller.statusCode)
    // Only news the window does not already show elsewhere.
    readonly property string footerStatus: statusIsProblem || showingDetail || ["idle", "loading", "waiting_peer", "awaiting_sas", "confirming", "connected"].includes(controller.statusCode) ? "" : controller.status
    readonly property bool canPair: !controller.busy && !controller.sessionActive && !controller.awaiting

    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowCloseButtonHint | Qt.WindowMaximizeButtonHint
    modality: Qt.WindowModal
    width: Kirigami.Units.gridUnit * 34
    height: Kirigami.Units.gridUnit * 36
    minimumWidth: Kirigami.Units.gridUnit * 24
    minimumHeight: Kirigami.Units.gridUnit * 22
    title: KI18n.i18nc("@title:window", "Devices")

    function open() {
        // Devices expose keys and Sync, so they stay closed while the vault is locked.
        if (vaultLocked)
            return;
        if (!visible) {
            x = screen.virtualX + Math.round((screen.width - width) / 2);
            y = screen.virtualY + Math.round((screen.height - height) / 2);
        }
        show();
        raise();
        requestActivate();
    }

    function parseInboundTransfer(value) {
        try {
            const parsed = JSON.parse(value || "{}");
            return parsed && typeof parsed === "object" ? parsed : ({
                    visible: false
                });
        } catch (error) {
            return ({
                    visible: false
                });
        }
    }

    function inboundPhaseLabel(transfer) {
        switch (transfer.phase) {
        case "assessing":
            return KI18n.i18nc("@info:progress", "Reviewing the offered key…");
        case "waiting_decision":
            return KI18n.i18nc("@info key transfer status", "Waiting for your decision");
        case "receiving":
            return KI18n.i18nc("@info key transfer status", "Receiving (%1 of %2 bytes)", transfer.received || 0, transfer.total || 0);
        case "importing":
            return KI18n.i18nc("@info key transfer status", "Importing into GnuPG");
        case "verifying":
            return KI18n.i18nc("@info key transfer status", "Checking the challenge");
        case "complete":
            return KI18n.i18nc("@info key transfer status", "Complete");
        case "rejected":
            return KI18n.i18nc("@info key transfer status", "Rejected");
        case "cancelled":
            return KI18n.i18nc("@info key transfer status", "Canceled by the phone");
        case "expired":
            return KI18n.i18nc("@info key status", "Expired");
        case "failed":
            return KI18n.i18nc("@info key transfer status", "Error");
        default:
            return "";
        }
    }

    function parseSnapshot(value) {
        try {
            const parsed = JSON.parse(value || "{}");
            return {
                revision: Number.isSafeInteger(parsed.revision) ? parsed.revision : 0,
                devices: Array.isArray(parsed.devices) ? parsed.devices.filter(device => device && typeof device === "object") : []
            };
        } catch (error) {
            return {
                revision: 0,
                devices: []
            };
        }
    }

    function parseSasRows(value) {
        try {
            const parsed = JSON.parse(value || "[]");
            return Array.isArray(parsed) ? parsed.filter(row => row && typeof row.emoji === "string" && typeof row.name === "string") : [];
        } catch (error) {
            return [];
        }
    }

    function shortId(value) {
        const id = String(value || "");
        return id.length > 12 ? id.slice(0, 12) + "…" : id;
    }

    function deviceName(device) {
        return String(device.alias || "").length > 0 ? String(device.alias) : String(device.displayName || KI18n.i18nc("@label fallback device name", "Device"));
    }

    function connectionLabel(state) {
        switch (state) {
        case "connected":
            return KI18n.i18nc("@info connection status", "Connected");
        case "connecting":
            return KI18n.i18nc("@info connection status", "Connecting");
        case "reconnecting":
            return KI18n.i18nc("@info connection status", "Reconnecting");
        case "failed":
            return KI18n.i18nc("@info connection status", "Connection interrupted");
        default:
            return KI18n.i18nc("@info connection status", "Disconnected");
        }
    }

    function connectionColor(state) {
        if (state === "connected")
            return Kirigami.Theme.positiveTextColor;
        if (state === "failed")
            return Kirigami.Theme.negativeTextColor;
        if (state === "connecting" || state === "reconnecting")
            return Kirigami.Theme.linkColor;
        return Kirigami.Theme.disabledTextColor;
    }

    function keyTransferLabel(phase) {
        switch (phase) {
        case "ready":
            return KI18n.i18nc("@info key transfer status", "Ready to send the chosen key");
        case "unsupported":
            return KI18n.i18nc("@info key transfer status", "This device cannot receive the key");
        case "waiting_acceptance":
            return KI18n.i18nc("@info key transfer status", "Waiting for you to accept on the phone");
        case "sending":
            return KI18n.i18nc("@info key transfer status", "Sending your key");
        case "waiting_receipt":
            return KI18n.i18nc("@info key transfer status", "Waiting for the phone to store it");
        case "complete":
            return KI18n.i18nc("@info key transfer status", "The phone stored your key and checked that it can decrypt");
        default:
            return syntheticTransferLabel(phase);
        }
    }

    function syntheticTransferLabel(phase) {
        switch (phase) {
        case "ready":
            return KI18n.i18nc("@info key transfer status", "Transfer test available");
        case "waiting_acceptance":
            return KI18n.i18nc("@info key transfer status", "Waiting for Android to accept");
        case "sending":
            return KI18n.i18nc("@info key transfer status", "Sending test key");
        case "waiting_receipt":
            return KI18n.i18nc("@info key transfer status", "Waiting for storage confirmation");
        case "complete":
            return KI18n.i18nc("@info key transfer status", "Android confirmed storage and the challenge");
        case "rejected":
            return KI18n.i18nc("@info key transfer status", "Android rejected the offer");
        case "cancelled":
            return KI18n.i18nc("@info key transfer status", "Transfer canceled");
        case "expired":
            return KI18n.i18nc("@info key transfer status", "The transfer expired");
        case "uncertain":
            return KI18n.i18nc("@info key transfer status", "Connection lost; the result is uncertain");
        case "failed":
            return KI18n.i18nc("@info key transfer status", "The transfer failed");
        default:
            return KI18n.i18nc("@info key transfer status", "This session does not support the test");
        }
    }

    function routeLine(device) {
        const family = ({
                ipv4: "IPv4",
                ipv6: "IPv6",
                mixed: "IPv4 / IPv6"
            })[device.addressFamily] || "";
        const route = String(device.routeLabel || KI18n.i18nc("@info:progress", "Checking route…"));
        return family ? route + " · " + family : route;
    }

    function hintForStatus(code) {
        switch (code) {
        case "waiting_peer":
            return dialog.reconnectFlow ? KI18n.i18n("Scan the QR code and choose Reconnect on Android. The connection code expires in 5 minutes.") : KI18n.i18n("On the phone, open Devices and choose Scan QR.");
        case "awaiting_sas":
            return KI18n.i18n("Compare the seven emoji and their names with Android. Confirm only if all of them match on both screens.");
        case "confirming":
            return KI18n.i18n("The other screen is confirming the comparison.");
        case "reconnecting":
            return KI18n.i18n("Trying to recover the authenticated session with this device.");
        case "closing":
            return KI18n.i18n("Closing the link. The device stays paired.");
        case "expired":
            return KI18n.i18n("The invitation expired. Create a new one to try again.");
        case "trust_error":
            return KI18n.i18n("The saved trust was not changed. Check the profile and reload the devices.");
        case "profile_error":
            return KI18n.i18n("Reload the devices. If the problem continues, check the application log.");
        case "keystore_error":
            return KI18n.i18n("Check that the system keyring is available and try again.");
        case "authentication_error":
            return KI18n.i18n("The device was not authenticated. Trust was not extended; create a new code to retry.");
        case "rejected":
            return KI18n.i18n("The pairing was rejected and no trust was granted.");
        case "cancelled":
            return KI18n.i18n("The operation was canceled. The trust already saved is kept.");
        case "transport_error":
            return KI18n.i18n("Check that both devices have a network connection and try again.");
        case "disconnected":
            return KI18n.i18n("The session is disconnected. The saved trust is kept; you can reconnect the device.");
        case "connected":
            return KI18n.i18n("The authenticated session is active. Closing this window does not disconnect it.");
        default:
            return "";
        }
    }

    function startPairing() {
        if (controller.sessionActive) {
            connectionLimit.open();
            return;
        }
        if (!canPair)
            return;
        reconnectFlow = false;
        autoInvite = false;
        pairingNew = true;
        controller.startPairing();
    }

    // Runs after a whole controller update, when the list of devices is final.
    function inviteIfEmpty() {
        if (visible && autoInvite && canPair && controller.statusCode === "idle") {
            autoInvite = false;
            if (devices.length === 0)
                startPairing();
        }
    }

    function renewInvitation() {
        if (visible && pairingNew && !reconnectFlow)
            startPairing();
    }

    function openSetup(deviceId) {
        setupPage.reset();
        keyStore.controller.refreshKeys();
        setupDeviceId = deviceId;
        selectedDeviceId = deviceId;
        networkOptionsVisible = false;
    }

    function keyTransferUnavailableText(device) {
        switch (Number(device.keyTransferUnavailableReason || 0)) {
        case 1:
            return KI18n.i18n("The phone has no fingerprint registered. Register it in its settings to receive the key.");
        case 2:
            return KI18n.i18n("The phone already stores the maximum number of keys.");
        case 3:
            return KI18n.i18n("The phone cannot receive keys right now.");
        default:
            return KI18n.i18n("This phone does not accept key transfers.");
        }
    }

    function openDevice(device) {
        if (comparing)
            return;
        selectedDeviceId = String(device.deviceId || "");
        networkOptionsVisible = false;
    }

    function reconnectDevice(device) {
        if (controller.sessionActive) {
            connectionLimit.open();
            return;
        }
        if (controller.busy || controller.syncBusy || controller.maintenanceBusy || device.trust !== "trusted")
            return;
        const index = devices.findIndex(candidate => candidate.deviceId === device.deviceId);
        if (index < 0)
            return;
        reconnectFlow = true;
        pairingNew = false;
        selectedDeviceId = "";
        controller.selectDevice(index);
        controller.startReconnect();
    }

    function forgetDevice(device) {
        forgetTargetId = String(device.deviceId || "");
        forgetTargetName = deviceName(device);
        resetRequested = false;
        deleteDialog.open();
    }

    function setVaultSync(deviceId, enabled) {
        syncMessageDeviceId = deviceId;
        if (enabled) {
            const device = devices.find(candidate => String(candidate.deviceId) === deviceId);
            syncKeysPicker.deviceId = deviceId;
            syncKeysPicker.recipient = device ? deviceName(device) : "";
            syncKeysPicker.phoneKeys = device && device.vaultKeys ? device.vaultKeys : null;
            syncKeysPicker.open();
        } else {
            controller.disableVaultSync(deviceId);
        }
    }

    function keyTitle(fingerprint) {
        const key = keyStore.entries.find(entry => String(entry.id).toUpperCase() === String(fingerprint).toUpperCase());
        return key ? key.title : String(fingerprint).slice(-16);
    }

    function vaultSyncKeyIds(deviceId) {
        try {
            return JSON.parse(controller.vaultSyncKeys)[deviceId] || [];
        } catch (error) {
            return [];
        }
    }

    function canTransferKey(key) {
        return !!key && key.hasSecret && key.statusCode === "valid" && key.canEncrypt && /^[A-Fa-f0-9]{40}$/.test(String(key.id));
    }

    function approveTestTransfer(device, fingerprint) {
        keyTransferDeviceId = String(device.deviceId);
        syntheticTransferApproval.deviceId = String(device.deviceId);
        syntheticTransferApproval.connectionGeneration = String(device.connectionGeneration);
        syntheticTransferApproval.recipient = deviceName(device);
        syntheticTransferApproval.fingerprint = fingerprint;
        syntheticTransferApproval.approved = false;
        syntheticTransferApproval.open();
    }

    function openAliasEditor(device) {
        aliasTargetId = String(device.deviceId || "");
        aliasDraft = String(device.alias || "");
        aliasDialog.open();
        aliasField.forceActiveFocus();
    }

    function saveAlias() {
        if (!aliasTargetId || controller.aliasBusy)
            return;
        controller.saveDeviceAlias(aliasTargetId, aliasDraft);
    }

    onSelectedDeviceIdChanged: {
        if (setupDeviceId.length > 0 && setupDeviceId !== selectedDeviceId) {
            setupDeviceId = "";
            setupPage.leave();
        }
    }

    onVisibleChanged: {
        if (visible) {
            autoInvite = true;
            controller.loadNetworkAddresses();
            controller.loadDevices();
            if (controller.awaiting)
                Qt.callLater(function () {
                    noMatchesButton.forceActiveFocus();
                });
        } else {
            aliasDialog.close();
            deleteDialog.close();
            syntheticTransferApproval.close();
            connectionLimit.close();
            autoInvite = false;
            pairingNew = false;
            selectedDeviceId = "";
            // Cancels an unfinished pairing and clears QR/SAS; an active session survives.
            controller.releaseUi();
        }
    }

    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: dialog.visible && !aliasDialog.opened && !deleteDialog.opened && !syntheticTransferApproval.opened && !inboundKeyDialog.opened && !connectionLimit.opened && !dialog.controller.maintenanceBusy
        onActivated: {
            if (dialog.showingDetail)
                dialog.selectedDeviceId = "";
            else
                dialog.close();
        }
    }

    Connections {
        target: dialog.controller
        function onAliasSaved(deviceId) {
            if (String(deviceId) === dialog.aliasTargetId)
                aliasDialog.close();
        }
        function onStatusCodeChanged() {
            const previous = dialog.lastStatusCode;
            const code = dialog.controller.statusCode;
            dialog.lastStatusCode = code;
            if (code === "waiting_peer")
                dialog.invitationShownAt = Date.now();
            else if (previous === "waiting_peer" && ["expired", "transport_error"].includes(code) && Date.now() - dialog.invitationShownAt >= dialog.renewableAfter)
                Qt.callLater(dialog.renewInvitation);
            if (dialog.autoInvite)
                Qt.callLater(dialog.inviteIfEmpty);
        }
        function onActiveDeviceIdChanged() {
            const deviceId = dialog.controller.activeDeviceId;
            if (!dialog.pairingNew || deviceId.length === 0)
                return;
            dialog.pairingNew = false;
            if (dialog.visible && dialog.controller.vaultSyncPeers.indexOf(deviceId) < 0)
                dialog.openSetup(deviceId);
        }
        function onAwaitingChanged() {
            if (dialog.controller.awaiting) {
                dialog.selectedDeviceId = "";
                Qt.callLater(function () {
                    noMatchesButton.forceActiveFocus();
                });
            }
        }
        function onBootstrapChanged() {
            if (dialog.controller.bootstrap.length === 0)
                dialog.showInvitationCode = false;
        }
    }

    header: PanelHeader {
        headerHeight: Kirigami.Units.gridUnit * 3
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            Controls.ToolButton {
                visible: dialog.showingDetail
                icon.name: "go-previous"
                text: KI18n.i18nc("@action:button", "Back to Devices")
                display: Controls.AbstractButton.IconOnly
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: text
                onClicked: dialog.selectedDeviceId = ""
            }
            Kirigami.Icon {
                visible: !dialog.showingDetail
                source: "network-connect"
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 4
                    text: dialog.showingDetail ? dialog.deviceName(dialog.selectedDevice) : KI18n.i18nc("@title", "Your devices")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: dialog.showingDetail ? KI18n.i18n("Device connection and options") : KI18n.i18n("Pair and connect your devices")
                    textFormat: Text.PlainText
                    color: Kirigami.Theme.disabledTextColor
                    elide: Text.ElideRight
                }
            }
            Controls.ToolButton {
                id: moreButton
                icon.name: "overflow-menu"
                text: KI18n.i18nc("@action:button", "More Options")
                display: Controls.AbstractButton.IconOnly
                Controls.ToolTip.visible: hovered
                Controls.ToolTip.text: text
                onClicked: moreMenu.popup(moreButton, 0, moreButton.height)
                Controls.Menu {
                    id: moreMenu
                    Controls.MenuItem {
                        text: KI18n.i18nc("@action:inmenu", "Connection Options")
                        icon.name: "network-wired"
                        checkable: true
                        checked: dialog.networkOptionsVisible
                        onTriggered: {
                            dialog.selectedDeviceId = "";
                            dialog.networkOptionsVisible = checked;
                        }
                    }
                    Controls.MenuItem {
                        text: KI18n.i18nc("@action:inmenu", "Refresh Devices and Networks")
                        icon.name: "view-refresh"
                        enabled: !dialog.controller.busy && !dialog.controller.awaiting
                        onTriggered: {
                            dialog.controller.loadDevices();
                            dialog.controller.loadNetworkAddresses();
                        }
                    }
                    Controls.MenuSeparator {}
                    Controls.MenuItem {
                        text: KI18n.i18nc("@action:inmenu", "Delete All Pairings…")
                        icon.name: "edit-clear-all"
                        enabled: !dialog.controller.busy && !dialog.controller.aliasBusy
                        onTriggered: {
                            dialog.resetRequested = true;
                            deleteDialog.open();
                        }
                    }
                }
            }
        }
    }

    DeviceDetailsPage {
        anchors.fill: parent
        visible: dialog.showingDetail && !dialog.showingSetup
        host: dialog
        modelData: dialog.selectedDevice || ({})
    }

    DeviceSetupPage {
        id: setupPage
        anchors.fill: parent
        visible: dialog.showingSetup
        host: dialog
        modelData: dialog.devices.find(device => String(device.deviceId) === dialog.setupDeviceId) || ({})
        onFinished: {
            if (stage === "done")
                dialog.close();
            else
                dialog.selectedDeviceId = "";
        }
    }

    Controls.ScrollView {
        id: pageScroll
        anchors.fill: parent
        visible: !dialog.showingDetail
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
            width: pageScroll.availableWidth
            spacing: Kirigami.Units.smallSpacing

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                visible: dialog.statusIsProblem
                type: ["expired", "rejected"].includes(dialog.controller.statusCode) ? Kirigami.MessageType.Warning : Kirigami.MessageType.Error
                text: dialog.controller.status + (dialog.statusHint.length > 0 ? "\n" + dialog.statusHint : "")
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                visible: dialog.controller.aliasError.length > 0 && !aliasDialog.opened
                type: Kirigami.MessageType.Warning
                text: dialog.controller.aliasError
            }
            // Invitation: QR first and as large as the window allows, the long code on request.
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Kirigami.Units.gridUnit
                Layout.preferredWidth: Math.max(Kirigami.Units.gridUnit * 11, Math.min(pageScroll.width - Kirigami.Units.gridUnit * 4, pageScroll.height - Kirigami.Units.gridUnit * 10))
                Layout.preferredHeight: Layout.preferredWidth
                color: "white"
                radius: Kirigami.Units.cornerRadius
                visible: dialog.waitingForPeer && dialog.controller.bootstrapQr.length > 0
                Image {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    source: dialog.controller.bootstrapQr
                    fillMode: Image.PreserveAspectFit
                    cache: false
                    asynchronous: true
                    smooth: false
                    Accessible.name: KI18n.i18n("Local pairing QR code")
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                Layout.bottomMargin: 0
                visible: dialog.waitingForPeer
                horizontalAlignment: Text.AlignHCenter
                text: dialog.statusHint
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            Controls.Label {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.waitingForPeer && text.length > 0
                horizontalAlignment: Text.AlignHCenter
                text: dialog.controller.emulatorMode ? KI18n.i18n("Emulator mode: only for Android on this computer.") : dialog.controller.networkSummary
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
            Controls.ToolButton {
                Layout.alignment: Qt.AlignHCenter
                visible: dialog.waitingForPeer
                text: dialog.showInvitationCode ? KI18n.i18nc("@action:button", "Hide Code") : KI18n.i18nc("@action:button", "Use a Code Instead of QR")
                icon.name: "edit-paste"
                onClicked: dialog.showInvitationCode = !dialog.showInvitationCode
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.waitingForPeer && dialog.showInvitationCode
                Controls.TextField {
                    Layout.fillWidth: true
                    text: dialog.controller.bootstrap
                    readOnly: true
                    selectByMouse: true
                    font.family: "monospace"
                    Accessible.name: KI18n.i18n("One-time invitation code")
                }
                Controls.Button {
                    text: KI18n.i18nc("@action:button", "Copy")
                    icon.name: "edit-copy"
                    onClicked: dialog.copyRequested(dialog.controller.bootstrap)
                }
            }

            // SAS comparison: the human decision, never a default action.
            Kirigami.ListSectionHeader {
                Layout.fillWidth: true
                visible: dialog.comparing
                text: KI18n.i18nc("@title", "Compare the seven items")
            }
            Controls.Label {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.comparing
                text: dialog.statusHint
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            GridLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.comparing
                columns: width >= Kirigami.Units.gridUnit * 30 ? 7 : width >= Kirigami.Units.gridUnit * 16 ? 4 : 2
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: dialog.sasRows
                    delegate: Rectangle {
                        id: sasCell
                        required property int index
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.minimumWidth: Kirigami.Units.gridUnit * 4
                        implicitHeight: sasColumn.implicitHeight + Kirigami.Units.largeSpacing * 2
                        radius: Kirigami.Units.cornerRadius
                        color: Kirigami.Theme.alternateBackgroundColor
                        ColumnLayout {
                            id: sasColumn
                            anchors.centerIn: parent
                            width: parent.width - Kirigami.Units.smallSpacing * 2
                            spacing: Kirigami.Units.smallSpacing
                            Controls.Label {
                                Layout.fillWidth: true
                                text: String(sasCell.modelData.emoji || "")
                                font.pixelSize: Kirigami.Units.gridUnit * 1.6
                                horizontalAlignment: Text.AlignHCenter
                                textFormat: Text.PlainText
                                Accessible.name: KI18n.i18nc("@info SAS emoji position and emoji", "Item %1: %2", sasCell.index + 1, String(sasCell.modelData.emoji || ""))
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                text: String(sasCell.modelData.name || "")
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.comparing
                text: dialog.sasReady ? KI18n.i18n("If a single emoji or name does not match, reject the pairing.") : KI18n.i18n("The full comparison could not be shown. Reject the pairing and try again.")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.controller.awaiting
                Item {
                    Layout.fillWidth: true
                }
                Controls.Button {
                    id: noMatchesButton
                    text: KI18n.i18nc("@action:button", "They Do Not Match")
                    icon.name: "dialog-cancel"
                    onClicked: dialog.controller.decide(false)
                }
                Controls.Button {
                    text: KI18n.i18nc("@action:button", "All 7 Match")
                    icon.name: "dialog-ok-apply"
                    enabled: dialog.sasReady
                    onClicked: dialog.controller.decide(true)
                }
            }

            // Network settings, folded by default. LAN and the Internet are
            // chosen automatically; the switches only restrict them. Each
            // control restores its binding after a click so later backend
            // updates stay visible.
            Kirigami.ListSectionHeader {
                Layout.fillWidth: true
                visible: dialog.networkOptionsVisible
                text: KI18n.i18nc("@title:group", "Network")
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.networkOptionsVisible
                spacing: Kirigami.Units.smallSpacing

                Controls.Switch {
                    Layout.fillWidth: true
                    text: KI18n.i18nc("@option:check", "Internet only through a VPN")
                    checked: dialog.controller.vpnOnly
                    enabled: !dialog.controller.maintenanceBusy
                    onToggled: {
                        dialog.controller.configurePrivacy(checked, dialog.controller.lanWithVpn, dialog.controller.relayOnly);
                        checked = Qt.binding(() => dialog.controller.vpnOnly);
                    }
                }
                Controls.Switch {
                    Layout.fillWidth: true
                    text: KI18n.i18nc("@option:check", "Local network with VPN")
                    checked: dialog.controller.lanWithVpn
                    enabled: !dialog.controller.maintenanceBusy
                    onToggled: {
                        dialog.controller.configurePrivacy(dialog.controller.vpnOnly, checked, dialog.controller.relayOnly);
                        checked = Qt.binding(() => dialog.controller.lanWithVpn);
                    }
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: dialog.controller.networkSummary
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.disabledTextColor
                }
            }

            // One host serves the signaling relay and the TURN broker.
            Kirigami.ListSectionHeader {
                Layout.fillWidth: true
                visible: dialog.networkOptionsVisible
                text: KI18n.i18nc("@title:group", "Signaling server")
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.networkOptionsVisible
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    Controls.TextField {
                        id: serverField
                        Layout.fillWidth: true
                        text: dialog.controller.signalingServer
                        enabled: !dialog.controller.busy && !dialog.controller.serverChecking
                        placeholderText: "signal.kryptopass.org"
                        Accessible.name: KI18n.i18n("Signaling server")
                        onEditingFinished: {
                            if (text !== dialog.controller.signalingServer)
                                dialog.controller.configureServer(text);
                        }
                    }
                    Controls.Button {
                        text: KI18n.i18nc("@action:button", "Check")
                        icon.name: "network-connect"
                        enabled: !dialog.controller.serverChecking
                        onClicked: dialog.controller.checkServer()
                    }
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: dialog.controller.serverStatus
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.disabledTextColor
                }
            }

            Kirigami.ListSectionHeader {
                Layout.fillWidth: true
                visible: dialog.networkOptionsVisible
                text: KI18n.i18nc("@title:group", "Advanced")
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.rightMargin: Kirigami.Units.largeSpacing
                visible: dialog.networkOptionsVisible
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    Controls.Label {
                        text: KI18n.i18nc("@label:listbox", "LAN interface:")
                        textFormat: Text.PlainText
                    }
                    Controls.ComboBox {
                        Layout.fillWidth: true
                        enabled: !dialog.controller.busy && !dialog.controller.maintenanceBusy
                        model: dialog.controller.lanInterfaces
                        currentIndex: dialog.controller.lanInterfaceIndex
                        Accessible.name: KI18n.i18n("LAN interface")
                        onActivated: index => {
                            dialog.controller.configureLanInterface(index);
                            currentIndex = Qt.binding(() => dialog.controller.lanInterfaceIndex);
                        }
                    }
                    Controls.ToolButton {
                        icon.name: "view-refresh"
                        text: KI18n.i18nc("@action:button", "Refresh Networks")
                        display: Controls.AbstractButton.IconOnly
                        Controls.ToolTip.visible: hovered
                        Controls.ToolTip.text: text
                        enabled: !dialog.controller.busy && !dialog.waitingForPeer && !dialog.controller.awaiting
                        onClicked: dialog.controller.loadNetworkAddresses()
                    }
                }
                // Debug builds only: TURN-only tests and the Android emulator.
                Controls.CheckBox {
                    Layout.fillWidth: true
                    visible: dialog.controller.debugBuild
                    text: KI18n.i18nc("@option:check", "Relay only (debug)")
                    checked: dialog.controller.relayOnly
                    enabled: !dialog.controller.maintenanceBusy
                    onToggled: {
                        dialog.controller.configurePrivacy(dialog.controller.vpnOnly, dialog.controller.lanWithVpn, checked);
                        checked = Qt.binding(() => dialog.controller.relayOnly);
                    }
                }
                Controls.CheckBox {
                    Layout.fillWidth: true
                    visible: dialog.controller.debugBuild
                    text: KI18n.i18nc("@option:check", "Android emulator on this computer (debug)")
                    checked: dialog.controller.emulatorMode
                    enabled: !dialog.controller.busy
                    onToggled: {
                        dialog.controller.configureEmulator(checked);
                        checked = Qt.binding(() => dialog.controller.emulatorMode);
                    }
                }
            }

            // Authorized devices as list rows, like the main window's panes.
            Kirigami.ListSectionHeader {
                Layout.fillWidth: true
                visible: dialog.devices.length > 0
                text: KI18n.i18nc("@title:group", "Authorized devices")
            }
            Controls.Label {
                Layout.fillWidth: true
                Layout.margins: Kirigami.Units.largeSpacing
                visible: dialog.devices.length === 0 && dialog.controller.statusCode === "loading"
                text: KI18n.i18nc("@info:progress", "Loading authorized devices…")
                textFormat: Text.PlainText
                color: Kirigami.Theme.disabledTextColor
            }
            Repeater {
                model: dialog.devices
                delegate: Controls.ItemDelegate {
                    id: deviceRow
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.leftMargin: Kirigami.Units.largeSpacing
                    Layout.rightMargin: Kirigami.Units.largeSpacing
                    leftPadding: Kirigami.Units.largeSpacing
                    rightPadding: Kirigami.Units.smallSpacing
                    topPadding: Kirigami.Units.largeSpacing
                    bottomPadding: Kirigami.Units.largeSpacing
                    text: dialog.deviceName(modelData)
                    enabled: !dialog.comparing
                    Accessible.description: dialog.connectionLabel(String(modelData.connection || ""))
                    onClicked: dialog.openDevice(modelData)
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Kirigami.Icon {
                            source: "smartphone"
                            fallback: "computer"
                            implicitWidth: Kirigami.Units.iconSizes.medium
                            implicitHeight: Kirigami.Units.iconSizes.medium
                            Accessible.ignored: true
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            Controls.Label {
                                Layout.fillWidth: true
                                text: dialog.deviceName(deviceRow.modelData)
                                textFormat: Text.PlainText
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            RowLayout {
                                spacing: Kirigami.Units.smallSpacing
                                Rectangle {
                                    implicitWidth: 7
                                    implicitHeight: 7
                                    radius: width / 2
                                    color: dialog.connectionColor(String(deviceRow.modelData.connection || ""))
                                    Accessible.ignored: true
                                }
                                Controls.Label {
                                    text: dialog.connectionLabel(String(deviceRow.modelData.connection || ""))
                                    color: dialog.connectionColor(String(deviceRow.modelData.connection || ""))
                                    textFormat: Text.PlainText
                                }
                            }
                        }
                        Controls.ToolButton {
                            id: deviceMenuButton
                            icon.name: "overflow-menu"
                            text: KI18n.i18n("More actions for %1", dialog.deviceName(deviceRow.modelData))
                            display: Controls.AbstractButton.IconOnly
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.text: KI18n.i18nc("@info:tooltip", "More actions")
                            onClicked: deviceMenu.popup(deviceMenuButton, 0, deviceMenuButton.height)
                            Controls.Menu {
                                id: deviceMenu
                                Controls.MenuItem {
                                    text: KI18n.i18nc("@action:inmenu", "View Details and Options")
                                    icon.name: "document-properties"
                                    onTriggered: dialog.openDevice(deviceRow.modelData)
                                }
                                Controls.MenuItem {
                                    text: deviceRow.modelData.isActive ? KI18n.i18nc("@action", "Disconnect") : KI18n.i18nc("@action", "Reconnect")
                                    icon.name: deviceRow.modelData.isActive ? "network-disconnect" : "network-connect"
                                    enabled: !dialog.controller.busy && !dialog.controller.syncBusy && !dialog.controller.maintenanceBusy && dialog.controller.statusCode !== "closing"
                                    onTriggered: {
                                        if (deviceRow.modelData.isActive)
                                            dialog.controller.disconnectPeer(String(deviceRow.modelData.deviceId));
                                        else
                                            dialog.reconnectDevice(deviceRow.modelData);
                                    }
                                }
                                Controls.MenuItem {
                                    text: KI18n.i18nc("@action:inmenu", "Rename…")
                                    icon.name: "edit-rename"
                                    enabled: !dialog.controller.aliasBusy && !dialog.controller.busy
                                    onTriggered: dialog.openAliasEditor(deviceRow.modelData)
                                }
                                Controls.MenuSeparator {}
                                Controls.MenuItem {
                                    text: KI18n.i18nc("@action", "Forget Device…")
                                    icon.name: "edit-delete"
                                    enabled: !dialog.controller.busy && !dialog.controller.aliasBusy
                                    onTriggered: dialog.forgetDevice(deviceRow.modelData)
                                }
                            }
                        }
                        Kirigami.Icon {
                            source: "go-next-symbolic"
                            implicitWidth: Kirigami.Units.iconSizes.small
                            implicitHeight: Kirigami.Units.iconSizes.small
                            Accessible.ignored: true
                        }
                    }
                }
            }

            Kirigami.PlaceholderMessage {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit * 3
                Layout.leftMargin: Kirigami.Units.gridUnit * 2
                Layout.rightMargin: Kirigami.Units.gridUnit * 2
                visible: dialog.devices.length === 0 && !dialog.controller.busy && !dialog.waitingForPeer && !dialog.comparing
                icon.name: "network-connect"
                text: KI18n.i18nc("@title placeholder", "No paired devices")
                explanation: KI18n.i18n("Pair KryptoPass for Android to keep a secure connection with this computer.")
                helpfulAction: Kirigami.Action {
                    text: KI18n.i18nc("@action:button", "Pair Device")
                    icon.name: "network-connect"
                    enabled: dialog.canPair || dialog.controller.sessionActive
                    onTriggered: dialog.startPairing()
                }
            }

            Item {
                Layout.preferredHeight: Kirigami.Units.largeSpacing
            }
        }
    }

    footer: PanelFooter {
        headerHeight: Kirigami.Units.gridUnit * 2.5
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            Controls.BusyIndicator {
                running: dialog.controller.busy && !dialog.waitingForPeer && !dialog.comparing
                visible: running
                implicitWidth: Kirigami.Units.iconSizes.smallMedium
                implicitHeight: Kirigami.Units.iconSizes.smallMedium
            }
            Controls.Label {
                Layout.fillWidth: true
                text: dialog.footerStatus
                textFormat: Text.PlainText
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                Controls.ToolTip.visible: truncated && footerHover.hovered
                Controls.ToolTip.text: text
                HoverHandler {
                    id: footerHover
                }
            }
            Controls.Button {
                text: KI18n.i18nc("@action:button", "Pair Device")
                visible: !dialog.showingDetail && dialog.devices.length > 0 && !dialog.waitingForPeer && !dialog.comparing
                icon.name: "network-connect"
                enabled: dialog.canPair || dialog.controller.sessionActive
                onClicked: dialog.startPairing()
            }
            Controls.Button {
                // With no devices there is nothing to go back to: closing cancels the invitation.
                readonly property bool cancels: dialog.controller.busy && dialog.devices.length > 0
                enabled: !dialog.controller.maintenanceBusy
                text: cancels ? KI18n.i18nc("@action:button", "Cancel") : KI18n.i18nc("@action:button", "Close")
                icon.name: cancels ? "dialog-cancel" : "dialog-close"
                onClicked: {
                    if (cancels)
                        dialog.controller.cancel();
                    else
                        dialog.close();
                }
            }
        }
    }

    Controls.Dialog {
        id: deleteDialog
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: dialog.resetRequested ? KI18n.i18nc("@title:window", "Delete All Pairings?") : KI18n.i18nc("@title:window", "Forget Device?")
        width: Math.min(Kirigami.Units.gridUnit * 24, dialog.width - Kirigami.Units.gridUnit * 2)
        standardButtons: Controls.Dialog.NoButton
        contentItem: Controls.Label {
            text: dialog.resetRequested ? KI18n.i18n("The connection will close, and this pairing profile's private identity, its authorizations and local names will be deleted. The vault and the OpenPGP keys are kept. To pair again, compare a new SAS.") : KI18n.i18n("The connection will close, and the authorization and local name of “%1” will be removed on this computer. Also forget this computer on Android before pairing them again. The vault and OpenPGP are kept.", dialog.forgetTargetName)
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
        }
        footer: Controls.DialogButtonBox {
            Controls.Button {
                text: KI18n.i18nc("@action:button", "Cancel")
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
            }
            Controls.Button {
                text: dialog.resetRequested ? KI18n.i18nc("@action:button", "Delete All Pairings") : KI18n.i18nc("@action:button", "Forget Device")
                icon.name: "edit-delete"
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.DestructiveRole
                onClicked: {
                    if (dialog.resetRequested)
                        dialog.controller.resetPairingProfile();
                    else
                        dialog.controller.forgetDevice(dialog.forgetTargetId);
                    deleteDialog.close();
                }
            }
            onRejected: deleteDialog.close()
        }
    }

    Controls.Dialog {
        id: connectionLimit
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: KI18n.i18nc("@title:window", "One Connection at a Time")
        width: Math.min(Kirigami.Units.gridUnit * 24, dialog.width - Kirigami.Units.gridUnit * 2)
        contentItem: Controls.Label {
            text: KI18n.i18n("You are now connected to %1. To connect another device, open this connection and press Disconnect. Your devices stay paired.", dialog.activeDeviceName)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        footer: Controls.DialogButtonBox {
            Controls.Button {
                text: KI18n.i18nc("@action:button dismiss", "Back")
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
            }
            Controls.Button {
                text: KI18n.i18nc("@action:button", "View Current Connection")
                enabled: dialog.activeDevice !== null
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.AcceptRole
            }
            onAccepted: {
                if (dialog.activeDevice)
                    dialog.openDevice(dialog.activeDevice);
                connectionLimit.close();
            }
            onRejected: connectionLimit.close()
        }
    }

    SyncKeysPicker {
        id: syncKeysPicker
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        host: dialog
        onKeysChosen: function (deviceId, fingerprints) {
            dialog.controller.enableVaultSync(deviceId, fingerprints);
        }
    }

    Controls.Dialog {
        id: syntheticTransferApproval
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        padding: Kirigami.Units.largeSpacing
        spacing: 0
        title: KI18n.i18nc("@title:window", "Confirm Sending the Test Key")
        width: Math.min(Kirigami.Units.gridUnit * 26, dialog.width - Kirigami.Units.gridUnit * 2)
        standardButtons: Controls.Dialog.NoButton
        property string deviceId: ""
        property string connectionGeneration: ""
        property string recipient: ""
        property string fingerprint: ""
        property bool approved: false
        readonly property var transferDevice: dialog.devices.find(device => String(device.deviceId || "") === deviceId) || ({})
        readonly property string transferPhase: String(transferDevice.syntheticTransferPhase || "ready")
        readonly property bool canConfirm: transferDevice.connection === "connected" && String(transferDevice.connectionGeneration) === connectionGeneration && transferPhase === "ready" && !dialog.controller.busy && !dialog.controller.syncBusy && !dialog.controller.maintenanceBusy && !dialog.controller.syntheticTransferPreparing
        readonly property bool transferPending: dialog.controller.syntheticTransferPreparing || ["waiting_acceptance", "sending", "waiting_receipt"].includes(transferPhase)

        onClosed: {
            if (approved && transferPending) {
                approved = false;
                console.info("Key transfer cancel from approval dialog closed");
                dialog.controller.cancelSyntheticKeyTransfer();
            }
        }
        onRejected: close()

        contentItem: Controls.ScrollView {
            id: approvalScroll
            contentWidth: availableWidth
            implicitHeight: Math.min(approvalContent.implicitHeight, Math.max(Kirigami.Units.gridUnit * 6, dialog.height - Kirigami.Units.gridUnit * 9))
            clip: true
            ColumnLayout {
                id: approvalContent
                width: approvalScroll.availableWidth
                spacing: Kirigami.Units.largeSpacing
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        text: KI18n.i18n("Recipient: %1", syntheticTransferApproval.recipient)
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: KI18n.i18n("Full fingerprint of the synthetic OpenPGP identity:")
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: syntheticTransferApproval.fingerprint
                        textFormat: Text.PlainText
                        font.family: "monospace"
                        wrapMode: Text.WrapAnywhere
                        Accessible.name: KI18n.i18n("Full fingerprint of the test key")
                    }
                }
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: !syntheticTransferApproval.approved
                    type: Kirigami.MessageType.Warning
                    text: KI18n.i18n("Only the synthetic test key will be sent, after Android accepts it. This confirmation authorizes a single transfer for this session.")
                }
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: !syntheticTransferApproval.approved && (syntheticTransferApproval.transferDevice.connection !== "connected" || String(syntheticTransferApproval.transferDevice.connectionGeneration) !== syntheticTransferApproval.connectionGeneration)
                    type: Kirigami.MessageType.Warning
                    text: KI18n.i18n("The connection or the key changed. Close this confirmation and choose the key again.")
                }
                Controls.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    visible: dialog.controller.syntheticTransferPreparing || syntheticTransferApproval.transferPending
                    running: visible
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: syntheticTransferApproval.approved
                    text: dialog.controller.syntheticTransferPreparing ? KI18n.i18nc("@info:progress", "Preparing the test key in GnuPG…") : dialog.syntheticTransferLabel(syntheticTransferApproval.transferPhase)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: syntheticTransferApproval.approved && dialog.controller.syntheticTransferError.length > 0
                    type: Kirigami.MessageType.Error
                    text: dialog.controller.syntheticTransferError
                }
            }
        }
        footer: Controls.DialogButtonBox {
            padding: syntheticTransferApproval.padding
            spacing: Kirigami.Units.smallSpacing * 2
            Controls.Button {
                text: syntheticTransferApproval.approved ? (syntheticTransferApproval.transferPending ? KI18n.i18nc("@action:button", "Cancel Transfer") : KI18n.i18nc("@action:button", "Close")) : KI18n.i18nc("@action:button", "Cancel")
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
                onClicked: {
                    if (syntheticTransferApproval.approved && syntheticTransferApproval.transferPending) {
                        console.info("Key transfer cancel from approval dialog cancel button");
                        dialog.controller.cancelSyntheticKeyTransfer();
                    }
                    syntheticTransferApproval.approved = false;
                    syntheticTransferApproval.close();
                }
            }
            Controls.Button {
                enabled: syntheticTransferApproval.approved ? !syntheticTransferApproval.transferPending : syntheticTransferApproval.canConfirm
                text: !syntheticTransferApproval.approved ? KI18n.i18nc("@action:button", "Confirm and Send") : dialog.controller.syntheticTransferPreparing ? KI18n.i18nc("@info:progress", "Preparing…") : syntheticTransferApproval.transferPending ? KI18n.i18nc("@info:progress", "Sending…") : syntheticTransferApproval.canConfirm ? KI18n.i18nc("@action:button", "Retry") : KI18n.i18nc("@action:button", "Back to Device")
                icon.name: syntheticTransferApproval.approved && !syntheticTransferApproval.transferPending ? (syntheticTransferApproval.canConfirm ? "view-refresh" : "go-previous") : "mail-send"
                // ActionRole keeps the dialog open: AcceptRole would close it, and closing
                // an approved, pending transfer cancels it in onClosed.
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
                onClicked: {
                    if (syntheticTransferApproval.approved && !syntheticTransferApproval.transferPending && !syntheticTransferApproval.canConfirm) {
                        dialog.selectedDeviceId = syntheticTransferApproval.deviceId;
                        syntheticTransferApproval.approved = false;
                        syntheticTransferApproval.close();
                        return;
                    }
                    if (!syntheticTransferApproval.canConfirm)
                        return;
                    syntheticTransferApproval.approved = true;
                    dialog.controller.startSyntheticKeyTransfer(syntheticTransferApproval.deviceId, syntheticTransferApproval.connectionGeneration, syntheticTransferApproval.fingerprint);
                }
            }
            onRejected: syntheticTransferApproval.close()
        }
    }

    Controls.Dialog {
        id: inboundKeyDialog
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        closePolicy: Controls.Popup.NoAutoClose
        title: KI18n.i18nc("@title:window", "Receive Your OpenPGP Key from the Phone")
        width: Math.min(Kirigami.Units.gridUnit * 28, dialog.width - Kirigami.Units.gridUnit * 2)
        standardButtons: Controls.Dialog.NoButton
        readonly property var transfer: dialog.inboundTransfer
        readonly property string phase: String(transfer.phase || "")
        readonly property bool working: ["assessing", "importing", "verifying"].includes(phase)

        contentItem: ColumnLayout {
            spacing: Kirigami.Units.mediumSpacing
            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18n("From: %1", String(inboundKeyDialog.transfer.deviceName || ""))
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18n("Full fingerprint of the offered key. Compare it with the one the phone shows:")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            Controls.Label {
                Layout.fillWidth: true
                text: String(inboundKeyDialog.transfer.fingerprint || "")
                textFormat: Text.PlainText
                font.family: "monospace"
                wrapMode: Text.WrapAnywhere
                Accessible.name: KI18n.i18n("Full fingerprint of the offered key")
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: String(inboundKeyDialog.transfer.assessmentMessage || "").length > 0
                type: ["new", "add_secret", "merge"].includes(String(inboundKeyDialog.transfer.assessment || "")) ? Kirigami.MessageType.Information : Kirigami.MessageType.Warning
                text: String(inboundKeyDialog.transfer.assessmentMessage || "")
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: inboundKeyDialog.transfer.canDecide === true
                text: KI18n.i18n("Only the passphrase-protected private key with this fingerprint will be accepted. After importing it, GnuPG may ask for its passphrase to check that it works.")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Controls.BusyIndicator {
                    running: inboundKeyDialog.working
                    visible: running
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: dialog.inboundPhaseLabel(inboundKeyDialog.transfer)
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.bold: true
                }
            }
            Controls.ProgressBar {
                Layout.fillWidth: true
                visible: inboundKeyDialog.phase === "receiving"
                from: 0
                to: Math.max(1, Number(inboundKeyDialog.transfer.total || 0))
                value: Number(inboundKeyDialog.transfer.received || 0)
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: String(inboundKeyDialog.transfer.message || "").length > 0
                type: inboundKeyDialog.transfer.error === true ? Kirigami.MessageType.Error : (inboundKeyDialog.phase === "complete" ? Kirigami.MessageType.Positive : Kirigami.MessageType.Information)
                text: String(inboundKeyDialog.transfer.message || "")
            }
        }
        footer: Controls.DialogButtonBox {
            Controls.Button {
                visible: inboundKeyDialog.transfer.canDecide === true || inboundKeyDialog.phase === "assessing"
                text: KI18n.i18nc("@action:button", "Reject")
                icon.name: "dialog-cancel"
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
                onClicked: dialog.controller.rejectInboundKeyTransfer()
            }
            Controls.Button {
                visible: inboundKeyDialog.transfer.canDecide === true
                text: KI18n.i18nc("@action:button", "Accept and Import")
                icon.name: "document-import"
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
                onClicked: dialog.controller.acceptInboundKeyTransfer()
            }
            Controls.Button {
                visible: inboundKeyDialog.transfer.finished === true
                text: KI18n.i18nc("@action:button", "Close")
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
                onClicked: dialog.controller.dismissInboundKeyTransfer()
            }
        }
    }

    Controls.Dialog {
        id: aliasDialog
        parent: Controls.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: KI18n.i18nc("@title:window", "Device Name")
        width: Math.min(Kirigami.Units.gridUnit * 22, dialog.width - Kirigami.Units.gridUnit * 2)
        standardButtons: Controls.Dialog.NoButton

        contentItem: ColumnLayout {
            spacing: Kirigami.Units.mediumSpacing
            Controls.TextField {
                id: aliasField
                Layout.fillWidth: true
                text: dialog.aliasDraft
                maximumLength: 64
                enabled: !dialog.controller.aliasBusy
                selectByMouse: true
                placeholderText: KI18n.i18nc("@title:window", "Device Name")
                Accessible.name: KI18n.i18n("Local device name")
                onTextEdited: dialog.aliasDraft = text
                onAccepted: {
                    dialog.aliasDraft = text;
                    dialog.saveAlias();
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18n("It is stored only on this computer.")
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.disabledTextColor
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: dialog.controller.aliasError.length > 0
                text: dialog.controller.aliasError
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: Kirigami.Theme.negativeTextColor
            }
        }
        footer: Controls.DialogButtonBox {
            Controls.Button {
                text: KI18n.i18nc("@action:button", "Remove Name")
                enabled: !dialog.controller.aliasBusy
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ResetRole
                onClicked: {
                    dialog.aliasDraft = "";
                    aliasField.text = "";
                    dialog.saveAlias();
                }
            }
            Controls.Button {
                text: KI18n.i18nc("@action:button", "Cancel")
                enabled: !dialog.controller.aliasBusy
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
                onClicked: aliasDialog.close()
            }
            Controls.Button {
                text: dialog.controller.aliasBusy ? KI18n.i18nc("@info:progress", "Saving…") : KI18n.i18nc("@action:button", "Save")
                enabled: !dialog.controller.aliasBusy
                // Not AcceptRole: the dialog closes only after aliasSaved confirms the write.
                Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
                onClicked: {
                    dialog.aliasDraft = aliasField.text;
                    dialog.saveAlias();
                }
            }
        }
    }
}
