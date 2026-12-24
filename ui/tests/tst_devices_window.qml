pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import org.kryptopass.desktop

TestCase {
    id: testCase
    name: "DevicesWindow"
    when: windowShown

    Component {
        id: controllerComponent
        QtObject {
            property bool busy: false
            property bool awaiting: false
            property bool emulatorMode: false
            property bool debugBuild: false
            property bool vpnOnly: false
            property bool lanWithVpn: true
            property bool relayOnly: false
            property string networkSummary: ""
            property string signalingServer: ""
            property string serverStatus: ""
            property bool serverChecking: false
            property var lanInterfaces: ["All"]
            property int lanInterfaceIndex: 0
            property string status: ""
            property string bootstrap: ""
            property string bootstrapQr: ""
            property string devicesSnapshot: "{}"
            property string sasEmojis: "[]"
            property string statusCode: ""
            property bool sessionActive: false
            property string activeDeviceId: ""
            property bool aliasBusy: false
            property string aliasError: ""
            property bool maintenanceBusy: false
            property bool syncBusy: false
            property string syntheticTransferFingerprint: ""
            property var vaultSyncPeers: []
            property string vaultSyncKeys: "{}"
            property string vaultSyncLockedKey: ""
            property string vaultSyncMessage: ""
            property bool vaultSyncFailed: false
            property bool vaultSyncBusy: false
            property string vaultSyncStanding: "{}"
            property bool syntheticTransferPreparing: false
            property string syntheticTransferError: ""
            property string inboundKeyTransfer: "{}"
            property int invitations: 0
            signal aliasSaved(string deviceId)
            function loadNetworkAddresses() {
            }
            function loadDevices() {
                statusCode = "loading";
            }
            function startPairing() {
                invitations += 1;
                busy = true;
                bootstrap = "code";
                statusCode = "waiting_peer";
            }
            function releaseUi() {
            }
            function cancelSyntheticKeyTransfer() {
            }
        }
    }

    Component {
        id: keysComponent
        QtObject {
            property var entries: [
                {
                    id: "A".repeat(40),
                    title: "Main",
                    email: "",
                    hasSecret: true,
                    statusCode: "valid",
                    canEncrypt: true
                }
            ]
            property QtObject controller: QtObject {
                property bool busy: false
                property string loadError: ""
                function refreshKeys() {
                }
            }
            function isPrimary(id) {
                return true;
            }
        }
    }

    Component {
        id: windowComponent
        DevicesWindow {}
    }

    function init() {
        failOnWarning(/TypeError|ReferenceError|Unable to assign/);
    }

    function createWindow() {
        const window = createTemporaryObject(windowComponent, testCase, {
            controller: createTemporaryObject(controllerComponent, testCase),
            keyStore: createTemporaryObject(keysComponent, testCase)
        });
        verify(window !== null);
        window.open();
        return window;
    }

    function phone() {
        return JSON.stringify({
            revision: 1,
            devices: [
                {
                    deviceId: "phone",
                    displayName: "Phone",
                    connection: "connected",
                    connectionGeneration: "1",
                    keyTransferVersion: 1,
                    syntheticTransferPhase: "ready",
                    vaultKeys: null,
                    alias: "",
                    isActive: true,
                    trust: "trusted"
                }
            ]
        });
    }

    function test_opening_with_nothing_paired_shows_the_invitation_and_then_the_setup() {
        const window = createWindow();
        const controller = window.controller;
        compare(controller.invitations, 0);
        controller.statusCode = "idle";
        tryCompare(controller, "invitations", 1);
        verify(window.waitingForPeer);
        controller.busy = false;
        controller.bootstrap = "";
        controller.sessionActive = true;
        controller.activeDeviceId = "phone";
        controller.devicesSnapshot = phone();
        controller.statusCode = "connected";
        verify(window.showingSetup);
        const send = findChild(window.contentItem, "setupSend");
        verify(send !== null);
        tryCompare(send, "visible", true);
        verify(send.enabled);
        // Leaving the setup shows the list, not the invitation again.
        window.selectedDeviceId = "";
        verify(!window.showingSetup);
        compare(controller.invitations, 1);
    }

    function test_an_unanswered_invitation_is_renewed_but_a_failed_one_is_not() {
        const window = createWindow();
        const controller = window.controller;
        controller.statusCode = "idle";
        tryCompare(controller, "invitations", 1);
        // It failed at once: retrying by itself would loop.
        controller.busy = false;
        controller.statusCode = "transport_error";
        wait(50);
        compare(controller.invitations, 1);

        window.renewableAfter = 0;
        window.startPairing();
        compare(controller.invitations, 2);
        controller.busy = false;
        controller.statusCode = "expired";
        tryCompare(controller, "invitations", 3);
        compare(controller.statusCode, "waiting_peer");

        // Rejected emojis are a decision, not an expiry.
        controller.busy = false;
        controller.statusCode = "rejected";
        wait(50);
        compare(controller.invitations, 3);
    }

    function test_paired_devices_are_listed_without_an_invitation() {
        const window = createWindow();
        // The controller reports "idle" before the list; the window waits for both.
        window.controller.statusCode = "idle";
        window.controller.devicesSnapshot = phone();
        wait(50);
        compare(window.controller.invitations, 0);
        window.openDevice(window.devices[0]);
        verify(window.showingDetail && !window.showingSetup);
        window.openSetup("phone");
        verify(window.showingSetup);
    }
}
