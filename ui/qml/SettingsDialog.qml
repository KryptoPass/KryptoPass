pragma ComponentBehavior: Bound
import QtQuick
import org.kde.kirigamiaddons.settings as KirigamiSettings
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// KDE's standard settings window (Kirigami Addons): a list of modules beside a
// FormCard page. Every change applies and is saved at once.
KirigamiSettings.ConfigurationView {
    id: root

    required property Backend.ShellController shellController
    required property Backend.SensitiveClipboard clipboard

    title: KI18n.i18nc("@title:window", "Configure %1", Application.displayName)
    modules: [
        KirigamiSettings.ConfigurationModule {
            moduleId: "general"
            text: KI18n.i18nc("@title:tab settings module", "General")
            icon.name: "preferences-system-symbolic"
            page: () => Qt.createComponent("org.kryptopass.desktop", "GeneralSettingsPage")
            initialProperties: () => ({
                    shell: root.shellController
                })
        },
        KirigamiSettings.ConfigurationModule {
            moduleId: "security"
            text: KI18n.i18nc("@title:tab settings module", "Security")
            icon.name: "security-high-symbolic"
            page: () => Qt.createComponent("org.kryptopass.desktop", "SecuritySettingsPage")
            initialProperties: () => ({
                    shell: root.shellController,
                    clipboard: root.clipboard
                })
        }
    ]
}
