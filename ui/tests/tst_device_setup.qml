pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import org.kryptopass.desktop

TestCase {
    id: testCase
    name: "DeviceSetup"
    width: 560
    height: 640
    visible: true
    when: windowShown

    readonly property string mainKey: "A".repeat(40)
    readonly property string otherKey: "B".repeat(40)

    Component {
        id: controllerComponent
        QtObject {
            property bool busy: false
            property bool syncBusy: false
            property bool maintenanceBusy: false
            property bool syntheticTransferPreparing: false
            property string syntheticTransferError: ""
            property var vaultSyncPeers: []
            property bool vaultSyncFailed: false
            property bool vaultSyncBusy: false
            property string vaultSyncMessage: ""
            property var calls: []
            function startVaultKeyTransfer(deviceId, generation, fingerprint, sync) {
                calls.push(["send", deviceId, generation, fingerprint, sync]);
            }
            function enableVaultSync(deviceId, keys) {
                calls.push(["sync", deviceId, keys]);
            }
            function renewSession(deviceId) {
                calls.push(["renew", deviceId]);
            }
            function cancelSyntheticKeyTransfer() {
                calls.push(["cancel"]);
            }
        }
    }

    Component {
        id: hostComponent
        QtObject {
            required property var controller
            property QtObject keyStore: QtObject {
                property var entries: [
                    {
                        id: testCase.otherKey,
                        title: "Other",
                        email: ""
                    },
                    {
                        id: testCase.mainKey,
                        title: "Main",
                        email: ""
                    }
                ]
                property QtObject controller: QtObject {
                    property bool busy: false
                    property string loadError: ""
                }
                function isPrimary(id) {
                    return id === testCase.mainKey;
                }
            }
            function deviceName(device) {
                return device.displayName || "";
            }
            function canTransferKey(key) {
                return true;
            }
            function keyTransferLabel(phase) {
                return phase;
            }
            function keyTransferUnavailableText(device) {
                return "unavailable";
            }
            property var certified: []
            function syncStanding(deviceId) {
                return {
                    certified: certified,
                    revoked: [],
                    setAside: 0
                };
            }
            function vaultSyncKeyIds(deviceId) {
                return [];
            }
        }
    }

    Component {
        id: pageComponent
        DeviceSetupPage {
            width: 520
            height: 600
        }
    }

    function init() {
        failOnWarning(/QML|TypeError|ReferenceError|Binding loop|Unable to assign/);
    }

    function device(phase, changes) {
        return Object.assign({
            deviceId: "phone",
            displayName: "Phone",
            connection: "connected",
            connectionGeneration: "4",
            keyTransferVersion: 1,
            syntheticTransferPhase: phase,
            vaultKeys: null
        }, changes || {});
    }

    function createPage(phase, changes) {
        const controller = createTemporaryObject(controllerComponent, testCase);
        const host = createTemporaryObject(hostComponent, testCase, {
            controller: controller
        });
        const page = createTemporaryObject(pageComponent, testCase, {
            host: host,
            modelData: device(phase, changes)
        });
        verify(page !== null);
        return page;
    }

    function press(page, name) {
        const button = findChild(page, name);
        verify(button !== null);
        tryCompare(button, "visible", true);
        mouseClick(button);
    }

    function test_one_press_sends_the_main_key_with_sync() {
        const page = createPage("ready");
        press(page, "setupSend");
        compare(page.host.controller.calls, [["send", "phone", "4", mainKey, true]]);
        compare(page.stage, "sending");
        for (const phase of ["waiting_acceptance", "sending", "waiting_receipt", "complete"])
            page.modelData = device(phase);
        compare(page.stage, "done");
        // The session renewed for Sync does not undo the result.
        page.modelData = device("unsupported", {
            connection: "reconnecting"
        });
        compare(page.stage, "done");
    }

    function test_sync_can_be_left_out() {
        const page = createPage("ready");
        press(page, "setupSync");
        press(page, "setupSend");
        compare(page.host.controller.calls[0][4], false);
        compare(page.sentWithSync, false);
    }

    function test_retry_gets_a_new_session_and_sends_once() {
        const page = createPage("ready");
        press(page, "setupSend");
        page.modelData = device("rejected");
        compare(page.stage, "failed");
        press(page, "setupSend");
        compare(page.host.controller.calls.length, 2);
        compare(page.host.controller.calls[1], ["renew", "phone"]);
        page.modelData = device("unsupported", {
            connection: "disconnected"
        });
        compare(page.stage, "sending");
        page.modelData = device("ready", {
            connectionGeneration: "5"
        });
        compare(page.host.controller.calls.length, 3);
        compare(page.host.controller.calls[2], ["send", "phone", "5", mainKey, true]);
    }

    function test_a_key_the_phone_holds_is_not_sent_again() {
        const page = createPage("ready", {
            vaultKeys: [mainKey]
        });
        press(page, "setupSend");
        compare(page.host.controller.calls, [["sync", "phone", mainKey]]);
        compare(page.stage, "done");
        // What the phone says is not proof: only its verified certificate is.
        verify(!page.certified);
        page.host.certified = [mainKey];
        verify(page.certified);
    }

    function test_lost_connection_and_errors_are_shown() {
        const page = createPage("ready");
        press(page, "setupSend");
        page.host.controller.syntheticTransferError = "no passphrase";
        compare(page.stage, "failed");
        compare(page.problem, "no passphrase");
        page.reset();
        press(page, "setupSend");
        page.modelData = device("unsupported", {
            connection: "disconnected"
        });
        compare(page.stage, "failed");
    }

    function test_leaving_cancels_only_an_unfinished_transfer() {
        const page = createPage("ready");
        page.leave();
        compare(page.host.controller.calls.length, 0);
        press(page, "setupSend");
        page.leave();
        compare(page.host.controller.calls[1], ["cancel"]);
        compare(page.stage, "form");
    }

    function test_a_phone_that_cannot_receive_blocks_sending() {
        const page = createPage("unsupported", {
            keyTransferVersion: 0
        });
        compare(findChild(page, "setupSend").enabled, false);
    }
}
