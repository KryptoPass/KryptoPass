pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// The one screen after pairing: which key the device gets and whether the vault syncs with it.
// Sending is the only confirmation here; the device asks for its own.
Controls.ScrollView {
    id: page
    // Owner of the key store and the device controller (the devices window).
    required property var host
    required property var modelData
    readonly property string deviceId: String(modelData.deviceId || "")
    readonly property string deviceName: host.deviceName(modelData)
    readonly property bool connected: modelData.connection === "connected"
    readonly property string phase: String(modelData.syntheticTransferPhase || "unsupported")
    readonly property bool syncOn: host.controller.vaultSyncPeers.indexOf(deviceId) >= 0

    readonly property var keys: host.keyStore.entries.filter(key => host.canTransferKey(key))
    // The person's choice; empty while the main key stands.
    property string chosenId: ""
    readonly property var chosenKey: keys.find(key => String(key.id) === chosenId) || keys.find(key => host.keyStore.isPrimary(String(key.id))) || keys[0] || null
    readonly property string fingerprint: chosenKey ? String(chosenKey.id) : ""
    // The device says it already holds this key: only Sync is left. A hint, never proof.
    readonly property bool alreadyThere: (modelData.vaultKeys || []).some(id => String(id).toUpperCase() === fingerprint.toUpperCase())
    // Core verified the device's certificate for this key.
    readonly property bool certified: host.syncStanding(deviceId).certified.indexOf(fingerprint.toUpperCase()) >= 0
    readonly property bool authorizing: host.controller.vaultSyncBusy
    property bool wantsSync: true
    property bool detailsOpen: false

    // "form", "sending", "done" or "failed".
    property string stage: "form"
    property string problem: ""
    property bool sentWithSync: false
    // A session carries one transfer: another one waits here for the new session.
    property bool waitingForSession: false

    readonly property bool idle: !host.controller.busy && !authorizing && !host.controller.syncBusy && !host.controller.maintenanceBusy && !host.controller.syntheticTransferPreparing
    readonly property bool canReceive: connected && Number(modelData.keyTransferVersion || 0) > 0
    readonly property bool transferEnded: isFinal(phase)
    readonly property bool sessionReady: canReceive && phase === "ready" && idle
    readonly property bool canStart: chosenKey !== null && idle && connected && (alreadyThere || (canReceive && (phase === "ready" || transferEnded)))
    signal finished

    implicitWidth: Kirigami.Units.gridUnit * 24
    contentWidth: availableWidth
    clip: true

    function isFinal(state) {
        return ["complete", "rejected", "cancelled", "expired", "failed", "uncertain"].includes(state);
    }

    function reset() {
        stage = "form";
        problem = "";
        chosenId = "";
        wantsSync = true;
        detailsOpen = false;
        waitingForSession = false;
    }

    function start() {
        if (!canStart)
            return;
        problem = "";
        sentWithSync = wantsSync || syncOn || alreadyThere;
        if (alreadyThere) {
            const others = host.vaultSyncKeyIds(deviceId).filter(id => String(id).toUpperCase() !== fingerprint.toUpperCase());
            host.controller.enableVaultSync(deviceId, others.concat([fingerprint]).join(","));
            stage = "done";
            return;
        }
        stage = "sending";
        if (transferEnded) {
            waitingForSession = true;
            host.controller.renewSession(deviceId);
        } else {
            send();
        }
    }

    function send() {
        waitingForSession = false;
        host.controller.startVaultKeyTransfer(deviceId, String(modelData.connectionGeneration), fingerprint, wantsSync);
    }

    // Leaving stops a transfer that did not finish.
    function leave() {
        if (stage === "sending") {
            console.info("Key transfer cancel from device setup");
            host.controller.cancelSyntheticKeyTransfer();
        }
        reset();
    }

    function fail(text) {
        if (stage !== "sending")
            return;
        waitingForSession = false;
        problem = text;
        stage = "failed";
    }

    onSessionReadyChanged: {
        if (stage === "sending" && waitingForSession && sessionReady)
            send();
    }
    onPhaseChanged: {
        if (stage !== "sending" || waitingForSession)
            return;
        if (phase === "complete")
            stage = "done";
        else if (isFinal(phase))
            fail(host.keyTransferLabel(phase));
    }
    onConnectedChanged: {
        if (!connected && !waitingForSession)
            fail(KI18n.i18n("Connection lost. Check whether the phone has the key before sending it again."));
    }
    Connections {
        target: page.host.controller
        function onSyntheticTransferErrorChanged() {
            if (page.host.controller.syntheticTransferError.length > 0)
                page.fail(page.host.controller.syntheticTransferError);
        }
    }

    ColumnLayout {
        width: page.availableWidth
        spacing: Kirigami.Units.largeSpacing

        // Form
        Kirigami.Heading {
            objectName: "setupTitle"
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.gridUnit
            Layout.bottomMargin: 0
            level: 2
            text: page.stage === "done" && page.certified && page.syncOn ? KI18n.i18nc("@title device setup finished", "%1 is ready", page.deviceName) : page.stage === "done" && !page.alreadyThere ? KI18n.i18nc("@title device setup, the key was sent", "Key sent to %1", page.deviceName) : KI18n.i18nc("@title", "Set up %1", page.deviceName)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            visible: page.stage === "form" || page.stage === "failed"
            spacing: Kirigami.Units.largeSpacing

            Controls.Label {
                text: KI18n.i18nc("@label:listbox", "Private key")
                font.weight: Font.DemiBold
                visible: page.keys.length > 0
            }
            Controls.ComboBox {
                id: keyBox
                objectName: "setupKey"
                Layout.fillWidth: true
                visible: page.keys.length > 0
                model: page.keys.map(key => key.title + (key.email ? " · " + key.email : ""))
                currentIndex: page.keys.indexOf(page.chosenKey)
                Accessible.name: KI18n.i18nc("@label:listbox", "Private key")
                onActivated: index => {
                    page.chosenId = String(page.keys[index].id);
                    currentIndex = Qt.binding(() => page.keys.indexOf(page.chosenKey));
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: page.keys.length > 0 && !page.alreadyThere
                text: KI18n.i18n("A copy goes to %1, still protected by its passphrase.", page.deviceName)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
            Controls.BusyIndicator {
                Layout.alignment: Qt.AlignHCenter
                visible: page.keys.length === 0 && page.host.keyStore.controller.busy
                running: visible
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.keys.length === 0 && !page.host.keyStore.controller.busy
                type: Kirigami.MessageType.Warning
                text: page.host.keyStore.controller.loadError || KI18n.i18n("There is no key that can be sent. Create or import one in Keys.")
            }
            Controls.CheckBox {
                objectName: "setupSync"
                Layout.fillWidth: true
                visible: !page.syncOn && !page.alreadyThere
                text: KI18n.i18nc("@option:check", "Sync the vault")
                checked: page.wantsSync
                onToggled: {
                    page.wantsSync = checked;
                    checked = Qt.binding(() => page.wantsSync);
                }
            }
            Controls.ToolButton {
                visible: page.chosenKey !== null
                text: KI18n.i18nc("@action:button", "Key Fingerprint")
                icon.name: page.detailsOpen ? "arrow-down" : "arrow-right"
                checkable: true
                checked: page.detailsOpen
                onClicked: page.detailsOpen = checked
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: page.detailsOpen && page.chosenKey !== null
                text: page.fingerprint.replace(/(.{4})/g, "$1 ").trim()
                textFormat: Text.PlainText
                font.family: Style.monospaceFamily
                wrapMode: Text.Wrap
                Accessible.name: KI18n.i18n("Key fingerprint")
            }
            Kirigami.InlineMessage {
                objectName: "setupProblem"
                Layout.fillWidth: true
                visible: page.stage === "failed"
                type: Kirigami.MessageType.Error
                text: page.problem
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: text.length > 0
                text: !page.connected ? KI18n.i18nc("@info:progress", "Waiting for the connection…") : !page.canReceive && !page.alreadyThere && page.idle ? page.host.keyTransferUnavailableText(page.modelData) : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                Controls.Button {
                    objectName: "setupSend"
                    highlighted: true
                    enabled: page.canStart
                    icon.name: page.stage === "failed" ? "view-refresh" : page.alreadyThere ? "folder-sync" : "document-send"
                    text: page.stage === "failed" ? KI18n.i18nc("@action:button", "Retry") : page.alreadyThere ? KI18n.i18nc("@action:button", "Sync the Vault") : page.wantsSync && !page.syncOn ? KI18n.i18nc("@action:button", "Send and Sync") : KI18n.i18nc("@action:button", "Send Key")
                    onClicked: page.start()
                }
                Controls.Button {
                    text: KI18n.i18nc("@action:button", "Not Now")
                    flat: true
                    onClicked: page.finished()
                }
            }
        }

        // Progress: what is happening, and where the person has to act.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.gridUnit
            visible: page.stage === "sending"
            spacing: Kirigami.Units.largeSpacing
            Controls.BusyIndicator {
                Layout.alignment: Qt.AlignHCenter
                running: page.stage === "sending"
            }
            Controls.Label {
                objectName: "setupProgress"
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: page.waitingForSession ? KI18n.i18nc("@info:progress", "Reconnecting with the phone…") : page.host.controller.syntheticTransferPreparing || page.phase === "ready" ? KI18n.i18nc("@info:progress", "Enter the key's passphrase in the GnuPG window.") : page.phase === "waiting_acceptance" ? KI18n.i18nc("@info:progress", "Accept the key on %1.", page.deviceName) : page.phase === "waiting_receipt" ? KI18n.i18nc("@info:progress", "%1 is storing the key…", page.deviceName) : page.host.keyTransferLabel(page.phase)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
            }
            Controls.Button {
                Layout.alignment: Qt.AlignHCenter
                text: KI18n.i18nc("@action:button", "Cancel")
                icon.name: "dialog-cancel"
                onClicked: page.leave()
            }
        }

        // Done
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            Layout.rightMargin: Kirigami.Units.gridUnit
            visible: page.stage === "done"
            spacing: Kirigami.Units.largeSpacing
            Repeater {
                model: (page.certified ? [KI18n.i18n("The phone proved that it has your key.")] : []).concat(!page.sentWithSync || !page.syncOn || page.authorizing || page.host.controller.vaultSyncFailed ? [] : page.connected ? [KI18n.i18n("Sync is on on this computer.")] : [KI18n.i18n("The vault will sync when the phone reconnects.")])
                delegate: RowLayout {
                    id: doneRow
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: "emblem-ok-symbolic"
                        color: Kirigami.Theme.positiveTextColor
                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                        implicitHeight: Kirigami.Units.iconSizes.smallMedium
                        Accessible.ignored: true
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: doneRow.modelData
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: page.authorizing
                spacing: Kirigami.Units.largeSpacing
                Controls.BusyIndicator {
                    running: page.authorizing
                    implicitWidth: Kirigami.Units.iconSizes.smallMedium
                    implicitHeight: implicitWidth
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: KI18n.i18nc("@info:progress", "Enter the key's passphrase in the GnuPG window.")
                    wrapMode: Text.Wrap
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: page.sentWithSync && !page.certified && !page.authorizing && !page.host.controller.vaultSyncFailed
                text: KI18n.i18n("Now turn on sync on the phone, in Linked devices > this computer.")
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                color: Kirigami.Theme.disabledTextColor
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: page.host.controller.vaultSyncFailed
                type: Kirigami.MessageType.Error
                text: page.host.controller.vaultSyncMessage
            }
            Controls.Button {
                objectName: "setupDone"
                highlighted: true
                text: KI18n.i18nc("@action:button", "Done")
                icon.name: "dialog-ok-apply"
                onClicked: page.finished()
            }
        }
    }
}
