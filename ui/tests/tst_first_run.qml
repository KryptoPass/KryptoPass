import QtQuick
import QtTest
import org.kryptopass.desktop

TestCase {
    id: testCase
    name: "FirstRun"
    width: 1100
    height: 750
    visible: true
    when: windowShown

    Component {
        id: screenComponent
        FirstRunScreen {
            width: testCase.width
            height: testCase.height
            keyStore: KeyStore {}
            importer: importerObject
        }
    }
    QtObject {
        id: importerObject
        property bool busy: false
        property bool reviewed: false
        property string importersJson: JSON.stringify([
            {
                id: "manager",
                name: "Manager",
                formats: ["json"],
                fileFilters: []
            }
        ])
        property string summaryJson: ""
        property string warningsJson: "[]"
        property string status: ""
        property string errorMessage: ""
        function clearSensitiveState() {
            reviewed = false;
            summaryJson = "";
        }
        function review(url, id) {
            summaryJson = JSON.stringify({
                items: 3,
                types: []
            });
            reviewed = true;
        }
    }
    SignalSpy {
        id: finished
        signalName: "setupFinished"
    }

    function button(item, label) {
        for (const child of item.children) {
            if (child.visible && child.text === label && child.clicked)
                return child;
            const found = button(child, label);
            if (found)
                return found;
        }
        return null;
    }
    function findPage(item) {
        for (const child of item.children) {
            const found = child.chooseFile ? child : findPage(child);
            if (found)
                return found;
        }
        return null;
    }
    function press(screen, label) {
        const target = button(screen, label);
        verify(target !== null, label);
        target.clicked();
    }

    Component {
        id: devicesComponent
        QtObject {
            id: host
            property var devices: []
            property var inboundTransfer: ({
                    visible: false
                })
            property int opened: 0
            property int closed: 0
            property int dismissed: 0
            property var controller: QtObject {
                function dismissInboundKeyTransfer() {
                    host.dismissed++;
                }
            }
            function open() {
                opened++;
            }
            function close() {
                closed++;
            }
            function deviceName(device) {
                return device.displayName;
            }
        }
    }

    function test_starting_from_scratch_imports_nothing() {
        const screen = createTemporaryObject(screenComponent, testCase);
        finished.clear();
        finished.target = screen;
        // Going back and choosing the other way must not keep the first choice.
        screen.importRequest = {
            items: 1
        };
        screen.phoneId = "phone";
        press(screen, "Start from Scratch");
        press(screen, "Continue");
        press(screen, "Later");
        compare(finished.count, 1);
        compare(screen.importRequest, null);
        compare(screen.phoneId, "");
    }

    function test_another_manager_imports_after_the_setup() {
        const screen = createTemporaryObject(screenComponent, testCase);
        finished.clear();
        finished.target = screen;
        press(screen, "I Already Have My Passwords…");
        press(screen, "In Another Password Manager");
        compare(screen.step, 6);
        press(screen, "Manager");
        compare(screen.step, 7);
        findPage(screen).chooseFile("file:///tmp/export.json");
        compare(importerObject.reviewed, false);
        press(screen, "Continue");
        press(screen, "Continue");
        press(screen, "Later");
        compare(finished.count, 1);
        compare(screen.importRequest.importerId, "manager");
        compare(screen.importRequest.items, 3);
    }

    function test_a_phone_brings_its_key() {
        const devices = createTemporaryObject(devicesComponent, testCase);
        const screen = createTemporaryObject(screenComponent, testCase, {
            devicesHost: devices
        });
        press(screen, "I Already Have My Passwords…");
        verify(!screen.receivingFromPhone);
        press(screen, "In KryptoPass on My Phone");
        verify(screen.receivingFromPhone);
        press(screen, "Pair…");
        compare(devices.opened, 1);
        devices.devices = [
            {
                deviceId: "phone",
                displayName: "Phone",
                connection: "connected"
            }
        ];
        compare(button(screen, "Pair…"), null);
        devices.inboundTransfer = {
            visible: true,
            phase: "receiving",
            deviceId: "phone",
            fingerprint: "0123 4567"
        };
        wait(0);
        compare(screen.step, 5);
        devices.inboundTransfer = {
            visible: true,
            phase: "complete",
            deviceId: "phone",
            fingerprint: "0123 4567"
        };
        tryCompare(screen, "step", 2);
        compare(screen.importedFingerprint, "01234567");
        compare(screen.phoneId, "phone");
        compare(devices.dismissed, 1);
        compare(devices.closed, 1);
    }

    function test_going_back_returns_to_where_the_person_was() {
        const screen = createTemporaryObject(screenComponent, testCase);
        press(screen, "Start from Scratch");
        press(screen, "Back");
        compare(screen.step, 0);
        press(screen, "I Already Have My Passwords…");
        press(screen, "In Another Password Manager");
        press(screen, "Back");
        compare(screen.step, 4);
    }

    function test_every_page_is_centered_data() {
        return [
            {
                tag: "welcome",
                step: 0,
                label: "Start from Scratch"
            },
            {
                tag: "origin",
                step: 4,
                label: "In Another Password Manager"
            },
            {
                tag: "phone",
                step: 5,
                label: "Pair…"
            }
        ];
    }
    function test_every_page_is_centered(data) {
        const screen = createTemporaryObject(screenComponent, testCase);
        screen.step = data.step;
        tryVerify(() => {
            const target = button(screen, data.label);
            const center = target ? target.mapToItem(screen, target.width / 2, 0).x : 0;
            return Math.abs(center - screen.width / 2) <= 2;
        });
    }

    function test_back_and_continue_sit_on_the_two_sides() {
        const screen = createTemporaryObject(screenComponent, testCase);
        screen.step = 1;
        const back = button(screen, "Back");
        const forward = button(screen, "Continue");
        const place = (item, x) => item.mapToItem(screen, x, item.height / 2);
        tryVerify(() => place(back, back.width).x < place(forward, 0).x);
        compare(Math.round(place(back, 0).y), Math.round(place(forward, 0).y));
        // Both edges are as far from the middle.
        tryVerify(() => Math.abs(place(back, 0).x + place(forward, forward.width).x - screen.width) <= 2);
    }

    function test_the_choices_share_one_width() {
        const screen = createTemporaryObject(screenComponent, testCase);
        compare(button(screen, "I Already Have My Passwords…").width, button(screen, "Start from Scratch").width);
        press(screen, "I Already Have My Passwords…");
        const phone = button(screen, "In KryptoPass on My Phone");
        tryVerify(() => phone.width >= 200);
        compare(button(screen, "In Another Password Manager").width, phone.width);
        compare(button(screen, "In a Backup").width, phone.width);
    }
}
