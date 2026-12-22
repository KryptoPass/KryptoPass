pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// KRunner: what it shows, what it copies and how often it asks.
FormCard.FormCardPage {
    id: root

    required property Backend.KRunnerSettingsController controller
    readonly property var layers: (Controls.ApplicationWindow.window as Kirigami.ApplicationWindow)?.pageStack.layers ?? null

    readonly property var enterOptions: [
        {
            text: KI18n.i18nc("@item:inlistbox what Enter copies", "Password"),
            value: "password"
        },
        {
            text: KI18n.i18nc("@item:inlistbox what Enter copies", "Username"),
            value: "username"
        },
        {
            text: KI18n.i18nc("@item:inlistbox what Enter copies", "Verification code"),
            value: "totp"
        }
    ]
    readonly property var confirmationOptions: [
        {
            text: KI18n.i18nc("@item:inlistbox copy confirmation", "Once per session"),
            description: KI18n.i18nc("@info", "The first copy can allow every item until you lock the vault."),
            value: "session"
        },
        {
            text: KI18n.i18nc("@item:inlistbox copy confirmation", "For each item"),
            description: KI18n.i18nc("@info", "KryptoPass asks the first time you copy from each item."),
            value: "entry"
        },
        {
            text: KI18n.i18nc("@item:inlistbox copy confirmation", "Never"),
            description: KI18n.i18nc("@info", "Copies without asking while the vault is open. Another program on your computer could take advantage of this without you noticing."),
            value: "automatic"
        }
    ]
    readonly property int confirmationIndex: Math.max(0, confirmationOptions.findIndex(option => option.value === controller.copyConfirmation))

    title: KI18n.i18nc("@title:tab settings module", "KRunner")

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
        title: KI18n.i18nc("@title:group", "General")
    }
    FormCard.FormCard {
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Search the vault from KRunner")
            description: KI18n.i18nc("@info", "Type kp and what you are looking for.")
            checked: root.controller.enabled
            onToggled: root.controller.setEnabled(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            enabled: root.controller.enabled
            text: KI18n.i18nc("@option:check", "Show username and website in results")
            checked: root.controller.showDetails
            onToggled: root.controller.setShowDetails(checked)
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Copy")
    }
    FormCard.FormCard {
        enabled: root.controller.enabled

        FormCard.FormComboBoxDelegate {
            text: KI18n.i18nc("@label:listbox", "Enter copies")
            description: KI18n.i18nc("@info", "If the item does not have it, copies the first available field.")
            model: root.enterOptions
            textRole: "text"
            valueRole: "value"
            currentIndex: Math.max(0, root.enterOptions.findIndex(option => option.value === root.controller.enterCopies))
            onActivated: root.controller.setEnterCopies(currentValue)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Copy passwords")
            checked: root.controller.copyPassword
            onToggled: root.controller.setCopyPassword(checked)
        }
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Copy usernames")
            checked: root.controller.copyUsername
            onToggled: root.controller.setCopyUsername(checked)
        }
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Copy verification codes")
            checked: root.controller.copyTotp
            onToggled: root.controller.setCopyTotp(checked)
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Security")
    }
    FormCard.FormCard {
        enabled: root.controller.enabled

        FormCard.FormComboBoxDelegate {
            text: KI18n.i18nc("@label:listbox", "Ask before copying")
            description: root.confirmationOptions[root.confirmationIndex].description
            model: root.confirmationOptions
            textRole: "text"
            valueRole: "value"
            currentIndex: root.confirmationIndex
            onActivated: root.controller.setCopyConfirmation(currentValue)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Show a notification after copying")
            checked: root.controller.notifyOnCopy
            onToggled: root.controller.setNotifyOnCopy(checked)
        }
    }

    FormCard.FormCard {
        Layout.topMargin: Kirigami.Units.largeSpacing * 2

        FormCard.FormButtonDelegate {
            icon.name: "configure"
            text: KI18n.i18nc("@action:button", "Advanced")
            description: KI18n.i18nc("@info", "Result priority and allowed programs")
            onClicked: root.layers?.push(advancedPage)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormButtonDelegate {
            icon.name: "edit-undo"
            text: KI18n.i18nc("@action:button", "Restore KRunner Defaults")
            onClicked: root.controller.resetToDefaults()
        }
    }

    Component {
        id: advancedPage
        KRunnerAdvancedPage {
            controller: root.controller
        }
    }

    // The settings window changes the page below the layer; leave the layer too.
    Connections {
        target: root.Controls.ApplicationWindow.window
        ignoreUnknownSignals: true
        function onCurrentModuleChanged() {
            while (root.layers && root.layers.depth > 1)
                root.layers.pop(null);
        }
    }
}
