pragma ComponentBehavior: Bound
import QtQuick
import org.kde.kirigamiaddons.formcard as FormCard
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// Startup, background and shortcuts.
FormCard.FormCardPage {
    id: root

    required property Backend.ShellController shell
    readonly property bool hasTraySurface: shell.plasmoidAvailable || (shell.trayAvailable && shell.showTrayIcon)

    title: KI18n.i18nc("@title:tab settings module", "General")

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Startup and background")
    }
    FormCard.FormCard {
        FormCard.FormSwitchDelegate {
            visible: root.shell.autostartAvailable
            text: KI18n.i18nc("@option:check", "Start with the session")
            description: KI18n.i18nc("@info", "Starts hidden, with the vault locked.")
            checked: root.shell.autostart
            onToggled: root.shell.setAutostart(checked)
        }
        FormCard.FormDelegateSeparator {
            visible: root.shell.autostartAvailable
        }
        FormCard.FormSwitchDelegate {
            visible: root.shell.trayAvailable && !root.shell.plasmoidAvailable
            text: KI18n.i18nc("@option:check", "Show icon in the system tray")
            checked: root.shell.showTrayIcon
            onToggled: root.shell.setShowTrayIcon(checked)
        }
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Keep running when the window is closed")
            description: root.hasTraySurface ? KI18n.i18nc("@info", "Devices stay connected and keep syncing.") : KI18n.i18nc("@info", "Needs the system tray.")
            enabled: root.hasTraySurface
            checked: root.shell.closeToTray
            onToggled: root.shell.setCloseToTray(checked)
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Keyboard")
    }
    FormCard.FormCard {
        FormCard.FormButtonDelegate {
            icon.name: "configure-shortcuts"
            text: KI18n.i18nc("@action:button", "Configure Keyboard Shortcuts…")
            onClicked: root.shell.configureShortcuts()
        }
    }
}
