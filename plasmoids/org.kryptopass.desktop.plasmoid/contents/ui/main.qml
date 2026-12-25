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

// Talks to the vault owner over org.kryptopass.Vault (docs/plan-api-dbus.md).
PlasmoidItem {
    id: root

    readonly property string serviceName: "org.kryptopass.Vault"
    readonly property string objectPath: "/org/kryptopass/Vault"
    readonly property bool running: serviceWatcher.registered
    readonly property bool inPanel: {
        const edges = [PlasmaCore.Types.TopEdge, PlasmaCore.Types.RightEdge, PlasmaCore.Types.BottomEdge, PlasmaCore.Types.LeftEdge];
        return edges.includes(Plasmoid.location);
    }
    // Locked until the owner says otherwise.
    readonly property bool locked: !root.running || sessionProperties.properties.Locked !== false
    readonly property bool unlocked: !root.locked
    readonly property string statusText: {
        if (!root.running)
            return KI18n.i18nd("org.kryptopass.desktop", "KryptoPass is not running");
        return root.locked ? KI18n.i18nd("org.kryptopass.desktop", "Vault locked") : KI18n.i18nd("org.kryptopass.desktop", "Vault unlocked");
    }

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
            if (serviceWatcher.registered)
                sessionProperties.updateAll();
            else
                root.expanded = false;
        }
    }

    // Session.Locked, kept current by PropertiesChanged.
    DBus.Properties {
        id: sessionProperties
        busType: DBus.BusType.Session
        service: root.serviceName
        path: root.objectPath
        iface: "org.kryptopass.Vault.Session"
    }

    // «Configure…» in the widget's menu opens KryptoPass's own settings, not
    // Plasma's generic page for this widget (it has nothing to configure).
    PlasmaCore.Action {
        id: configureAction
        text: KI18n.i18nd("org.kryptopass.desktop", "Configure KryptoPass…")
        icon.name: "configure"
        enabled: root.running
        onTriggered: root.invokeAndClose("Window", "Configure")
    }

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: KI18n.i18nd("org.kryptopass.desktop", "Open KryptoPass")
            icon.name: "window-new"
            enabled: root.running
            onTriggered: root.locked ? root.invokeAndClose("Session", "RequestUnlock") : root.invokeAndClose("Window", "Show")
        }
    ]

    Component.onCompleted: Plasmoid.setInternalAction("configure", configureAction)

    function invoke(iface, member, args) {
        if (!root.running)
            return;
        DBus.SessionBus.asyncCall({
            service: root.serviceName,
            path: root.objectPath,
            iface: "org.kryptopass.Vault." + iface,
            member: member,
            arguments: args ?? []
        });
    }

    function invokeAndClose(iface, member, args) {
        root.invoke(iface, member, args);
        root.expanded = false;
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
                onClicked: root.locked ? root.invokeAndClose("Session", "RequestUnlock") : root.invokeAndClose("Window", "Show")
            }
            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "document-new"
                text: KI18n.i18nd("org.kryptopass.desktop", "New Item…")
                enabled: root.unlocked
                onClicked: root.invokeAndClose("Window", "NewItem")
            }
            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "edit-find"
                text: KI18n.i18nd("org.kryptopass.desktop", "Search the Vault…")
                enabled: root.unlocked
                onClicked: root.invokeAndClose("Window", "Search", [""])
            }
            PlasmaComponents3.Button {
                Layout.fillWidth: true
                icon.name: "object-locked"
                text: KI18n.i18nd("org.kryptopass.desktop", "Lock Vault")
                enabled: root.unlocked
                onClicked: root.invokeAndClose("Session", "RequestLock")
            }
            Item {
                Layout.fillHeight: true
            }
        }
    }
}
