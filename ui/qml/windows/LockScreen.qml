pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

// Covers the vault while it is locked so names, folders and counts stay hidden.
Rectangle {
    id: root

    property bool unlockEnabled: true
    property bool unlocking: false
    property string errorMessage: ""
    signal unlockRequested

    color: Kirigami.Theme.backgroundColor
    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false

    onVisibleChanged: {
        if (visible)
            Qt.callLater(unlockButton.forceActiveFocus);
    }

    // The window may be shown again long after this cover was.
    readonly property bool inUse: visible && Window.active
    onInUseChanged: {
        if (inUse)
            unlockButton.forceActiveFocus();
    }

    // Swallows pointer input so nothing behind the cover reacts.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 4, Kirigami.Units.gridUnit * 26)
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            Layout.alignment: Qt.AlignHCenter
            source: "object-locked"
            implicitWidth: Kirigami.Units.iconSizes.enormous
            implicitHeight: Kirigami.Units.iconSizes.enormous
            color: Kirigami.Theme.disabledTextColor
        }
        Kirigami.Heading {
            Layout.fillWidth: true
            level: 1
            text: KI18n.i18n("%1 is locked", Application.displayName)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: root.errorMessage.length > 0 && !root.unlocking
            type: Kirigami.MessageType.Warning
            text: root.errorMessage
        }
        Controls.Button {
            id: unlockButton
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.minimumWidth: Kirigami.Units.gridUnit * 14
            text: root.unlocking ? KI18n.i18nc("@info:progress", "Unlocking…") : KI18n.i18nc("@action:button", "Unlock")
            icon.name: "object-unlocked"
            highlighted: true
            enabled: root.unlockEnabled && !root.unlocking
            onClicked: root.unlockRequested()
            Keys.onReturnPressed: root.unlockRequested()
            Keys.onEnterPressed: root.unlockRequested()
        }
    }
}
