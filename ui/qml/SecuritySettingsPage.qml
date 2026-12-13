pragma ComponentBehavior: Bound
import QtQuick
import org.kde.kirigamiaddons.formcard as FormCard
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// Automatic lock and clipboard clearing.
FormCard.FormCardPage {
    id: root

    required property Backend.ShellController shell
    required property Backend.SensitiveClipboard clipboard

    readonly property var idleOptions: [
        {
            text: KI18n.i18nc("@item:inlistbox idle lock", "Off"),
            seconds: 0
        },
        {
            text: KI18n.i18nc("@item:inlistbox idle lock", "1 minute"),
            seconds: 60
        },
        {
            text: KI18n.i18nc("@item:inlistbox idle lock", "5 minutes"),
            seconds: 300
        },
        {
            text: KI18n.i18nc("@item:inlistbox idle lock", "15 minutes"),
            seconds: 900
        }
    ]
    readonly property var clipboardOptions: [
        {
            text: KI18n.i18nc("@item:inlistbox clipboard clearing", "Off"),
            seconds: 0
        },
        {
            text: KI18n.i18nc("@item:inlistbox clipboard clearing", "15 seconds"),
            seconds: 15
        },
        {
            text: KI18n.i18nc("@item:inlistbox clipboard clearing", "30 seconds"),
            seconds: 30
        },
        {
            text: KI18n.i18nc("@item:inlistbox clipboard clearing", "60 seconds"),
            seconds: 60
        }
    ]

    title: KI18n.i18nc("@title:tab settings module", "Security")

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Vault")
    }
    FormCard.FormCard {
        FormCard.FormComboBoxDelegate {
            text: KI18n.i18nc("@label:listbox", "Lock after inactivity")
            model: root.idleOptions
            textRole: "text"
            valueRole: "seconds"
            currentIndex: Math.max(0, root.idleOptions.findIndex(option => option.seconds === root.shell.idleLockSeconds))
            onActivated: root.shell.setIdleLockSeconds(currentValue)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormComboBoxDelegate {
            text: KI18n.i18nc("@label:listbox", "Clear copied secrets after")
            model: root.clipboardOptions
            textRole: "text"
            valueRole: "seconds"
            currentIndex: Math.max(0, root.clipboardOptions.findIndex(option => option.seconds === root.clipboard.autoClearSeconds))
            onActivated: root.clipboard.autoClearSeconds = currentValue
        }
    }
}
