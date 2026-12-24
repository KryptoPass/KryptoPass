pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// The extension in each browser. The browser does the work when it starts;
// here it is asked for or taken back.
FormCard.FormCardPage {
    id: root

    required property Backend.BrowsersController controller
    readonly property var browsers: JSON.parse(controller.browsersJson)
    readonly property bool active: (Controls.ApplicationWindow.window as Controls.ApplicationWindow)?.active ?? false

    function stateText(state: string): string {
        switch (state) {
        case "on":
            return KI18n.i18nc("@info:status extension", "Installed");
        case "installing":
            return KI18n.i18nc("@info:status extension", "Restart the browser to finish installing");
        case "removing":
            return KI18n.i18nc("@info:status extension", "Restart the browser to finish removing");
        case "refused":
            return KI18n.i18nc("@info:status extension", "You removed it in the browser, which no longer lets KryptoPass install it");
        default:
            return KI18n.i18nc("@info:status extension", "Not installed");
        }
    }

    title: KI18n.i18nc("@title:tab settings module", "Browsers")

    Component.onCompleted: controller.refresh()
    // The user comes back from restarting the browser.
    onActiveChanged: if (active)
        controller.refresh()

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 2
        Layout.rightMargin: Kirigami.Units.largeSpacing * 2
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        visible: !!root.controller.errorMessage
        type: Kirigami.MessageType.Error
        text: root.controller.errorMessage
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "KryptoPass extension")
    }
    FormCard.FormCard {
        FormCard.FormTextDelegate {
            visible: root.browsers.length === 0
            text: KI18n.i18nc("@info", "No compatible browser found")
            description: KI18n.i18nc("@info", "Brave, Chromium and Google Chrome are supported.")
        }
        Repeater {
            model: root.browsers
            delegate: FormCard.FormTextDelegate {
                id: row

                required property var modelData
                readonly property bool wanted: ["on", "installing"].includes(modelData.state)

                icon.name: modelData.icon
                text: modelData.name
                description: root.stateText(modelData.state)
                trailing: Controls.Button {
                    visible: row.modelData.state !== "refused"
                    icon.name: row.wanted ? "edit-delete-remove" : "install"
                    text: row.wanted ? KI18n.i18nc("@action:button extension", "Remove") : KI18n.i18nc("@action:button extension", "Install")
                    Accessible.name: row.wanted ? KI18n.i18nc("@action:button accessible, %1 is a browser", "Remove from %1", row.modelData.name) : KI18n.i18nc("@action:button accessible, %1 is a browser", "Install in %1", row.modelData.name)
                    onClicked: row.wanted ? root.controller.remove(row.modelData.id) : root.controller.install(row.modelData.id)
                }
            }
        }
    }
}
