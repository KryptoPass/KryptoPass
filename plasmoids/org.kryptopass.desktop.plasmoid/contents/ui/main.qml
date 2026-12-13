pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid
import org.kde.plasma.workspace.dbus as DBus

PlasmoidItem {
    id: root

    readonly property string serviceName: "org.kryptopass.desktop"
    readonly property string objectPath: "/Vault"
    readonly property string interfaceName: "org.kryptopass.desktop.Vault"
    readonly property bool running: serviceWatcher.registered
    readonly property bool inPanel: {
        const edges = [PlasmaCore.Types.TopEdge, PlasmaCore.Types.RightEdge, PlasmaCore.Types.BottomEdge, PlasmaCore.Types.LeftEdge];
        return edges.includes(Plasmoid.location);
    }
    readonly property bool unlocked: running && !root.locked
    readonly property string statusText: {
        if (!root.running)
            return KI18n.i18nd("org.kryptopass.desktop", "KryptoPass is not running");
        return root.locked ? KI18n.i18nd("org.kryptopass.desktop", "Vault locked") : KI18n.i18nd("org.kryptopass.desktop", "Vault unlocked");
    }

    property bool locked: true
    property bool checking: false

    Plasmoid.icon: root.inPanel ? "org.kryptopass.desktop-symbolic" : "org.kryptopass.desktop"
    Plasmoid.title: KI18n.i18nd("org.kryptopass.desktop", "KryptoPass")
    // Show the drawer tile only while the app is running. Like KClock, use HiddenStatus
    // when the D-Bus service is gone; the system tray may keep the applet loaded.
    Plasmoid.status: root.running ? PlasmaCore.Types.PassiveStatus : PlasmaCore.Types.HiddenStatus
    toolTipMainText: KI18n.i18nd("org.kryptopass.desktop", "KryptoPass")
    toolTipSubText: root.statusText

    DBus.DBusServiceWatcher {
        id: serviceWatcher
        busType: DBus.BusType.Session
        watchedService: root.serviceName
        onRegisteredChanged: {
            if (serviceWatcher.registered) {
                root.refreshLocked();
                refreshTimer.restart();
                return;
            }
            refreshTimer.stop();
            root.expanded = false;
            root.locked = true;
            root.checking = false;
        }
    }

    Timer {
        id: refreshTimer
        interval: 800
        repeat: false
        onTriggered: root.refreshLocked()
    }

    Timer {
        // The service name appears before /Vault is exported, so keep retrying.
        interval: root.expanded ? 1500 : 5000
        repeat: true
        running: root.running
        onTriggered: root.refreshLocked()
    }

    // «Configure…» in the widget's menu opens KryptoPass's own settings, not
    // Plasma's generic page for this widget (it has nothing to configure).
    PlasmaCore.Action {
        id: configureAction
        text: KI18n.i18nd("org.kryptopass.desktop", "Configure KryptoPass…")
        icon.name: "configure"
        enabled: root.running
        onTriggered: root.invokeAndClose("Configure")
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: KI18n.i18nd("org.kryptopass.desktop", "Devices…")
            icon.name: "smartphone"
            enabled: root.running
            onTriggered: root.invokeAndClose("ShowDevices")
        }
    ]

    Component.onCompleted: {
        Plasmoid.setInternalAction("configure", configureAction);
        root.refreshLocked();
        if (root.running)
            refreshTimer.restart();
    }
    onExpandedChanged: function (expanded) {
        if (expanded)
            root.refreshLocked();
    }

    function refreshLocked() {
        if (!root.running) {
            root.locked = true;
            root.checking = false;
            return;
        }
        if (root.checking)
            return;
        root.checking = true;
        DBus.SessionBus.asyncCall({
            service: root.serviceName,
            path: root.objectPath,
            iface: root.interfaceName,
            member: "IsLocked"
        }, function (reply) {
            root.locked = Boolean(reply.value);
            root.checking = false;
        }, function (error) {
            root.locked = true;
            root.checking = false;
            console.debug("KryptoPass: vault state unavailable yet");
        });
    }

    function invoke(member) {
        if (!root.running)
            return;
        DBus.SessionBus.asyncCall({
            service: root.serviceName,
            path: root.objectPath,
            iface: root.interfaceName,
            member: member
        });
    }

    function invokeAndClose(member) {
        root.invoke(member);
        root.expanded = false;
        refreshTimer.restart();
    }

    fullRepresentation: PlasmaExtras.Representation {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 18
        Layout.minimumHeight: Kirigami.Units.gridUnit * 10
        collapseMarginsHint: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Icon {
                    source: root.locked ? "object-locked" : "object-unlocked"
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: root.statusText
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "window-new"
                text: root.locked ? KI18n.i18nd("org.kryptopass.desktop", "Unlock in KryptoPass…") : KI18n.i18nd("org.kryptopass.desktop", "Open KryptoPass")
                enabled: root.running
                onClicked: root.invokeAndClose("ShowWindow")
            }
            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "document-new"
                text: KI18n.i18nd("org.kryptopass.desktop", "New Item…")
                enabled: root.unlocked && !root.checking
                onClicked: root.invokeAndClose("NewEntry")
            }
            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "edit-find"
                text: KI18n.i18nd("org.kryptopass.desktop", "Search the Vault…")
                enabled: root.unlocked && !root.checking
                onClicked: root.invokeAndClose("Search")
            }
            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "object-locked"
                text: KI18n.i18nd("org.kryptopass.desktop", "Lock Vault")
                enabled: root.unlocked && !root.checking
                onClicked: {
                    root.locked = true;
                    root.invokeAndClose("Lock");
                }
            }
            Item {
                Layout.fillHeight: true
            }
        }
    }
}
