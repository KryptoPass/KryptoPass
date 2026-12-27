import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kryptopass.desktop as Backend

// Says beside the fields that another password was written there. It never takes the
// keyboard: the user goes on in the page.
PagePanel {
    id: root

    required property Backend.ShellController shellController

    takesKeyboard: false
    prefersAbove: true
    layerScope: "kryptopass-adjusted-password"
    title: label.text

    Connections {
        target: root.shellController
        function onBusActionRequested(action) {
            if (action === "passwordAdjusted") {
                root.show(JSON.parse(root.shellController.adjustedPassword()), false);
                goneTimer.restart();
            } else if (action === "newPasswordChanged" || action === "fillChoiceChanged") {
                root.hideForGood();
            }
        }
    }
    Timer {
        id: goneTimer
        interval: 6000
        onTriggered: root.hideForGood()
    }

    mainItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.Window

        TapHandler {
            onTapped: root.hideForGood()
        }
        Kirigami.Icon {
            Layout.margins: Kirigami.Units.smallSpacing
            source: "org.kryptopass.desktop"
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: implicitWidth
        }
        Controls.Label {
            id: label
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            text: root.request?.text ?? ""
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
}
