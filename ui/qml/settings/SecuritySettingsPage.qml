pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// Automatic lock, clipboard clearing and vault access permissions.
FormCard.FormCardPage {
    id: root

    required property Backend.ShellController shell
    required property Backend.SensitiveClipboard clipboard

    property var grants: ({
            readers: [],
            allEntries: [],
            entries: [],
            neverSave: []
        })
    readonly property var allEntries: Array.isArray(grants.allEntries) ? grants.allEntries : []
    readonly property var entries: Array.isArray(grants.entries) ? grants.entries : []
    readonly property var neverSave: Array.isArray(grants.neverSave) ? grants.neverSave : []
    readonly property var readers: Array.isArray(grants.readers) ? grants.readers : []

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

    function refreshGrants() {
        try {
            root.grants = JSON.parse(root.shell.busGrants());
        } catch (error) {
            root.grants = {
                readers: [],
                allEntries: [],
                entries: [],
                neverSave: []
            };
        }
    }

    function revoke(kind, program, itemId) {
        root.shell.revokeBusGrant(kind, program, itemId || "");
        root.refreshGrants();
    }

    title: KI18n.i18nc("@title:tab settings module", "Security")

    Component.onCompleted: refreshGrants()

    Connections {
        target: root.shell
        function onBusActionRequested(action, argument) {
            if (action === "grantsChanged" || action === "approvalsChanged" || action === "lock")
                root.refreshGrants();
        }
    }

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

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "All entries until lock")
    }
    FormCard.FormCard {
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@info", "Programs allowed to copy secrets from every entry until you lock the vault. These permissions are temporary.")
                wrapMode: Text.Wrap
                opacity: 0.75
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: root.allEntries.length === 0
                text: KI18n.i18nc("@info", "No program has this permission.")
                wrapMode: Text.Wrap
                opacity: 0.65
            }
            Repeater {
                model: root.allEntries
                delegate: RowLayout {
                    id: allRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: "dialog-password"
                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                        implicitHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Controls.Label {
                            Layout.fillWidth: true
                            text: allRow.modelData.name
                            wrapMode: Text.Wrap
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            visible: allRow.modelData.program !== allRow.modelData.name
                            text: allRow.modelData.program
                            wrapMode: Text.WrapAnywhere
                            opacity: 0.55
                            font: Kirigami.Theme.smallFont
                        }
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button %1 is a program name", "Revoke permission for %1", allRow.modelData.name)
                        icon.name: "edit-delete"
                        display: Controls.AbstractButton.IconOnly
                        Accessible.name: text
                        onClicked: root.revoke("all", allRow.modelData.program, "")
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                }
            }
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Individual entries until lock")
    }
    FormCard.FormCard {
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@info", "Programs allowed to copy or fill secrets from one specific entry until you lock the vault. These permissions are temporary.")
                wrapMode: Text.Wrap
                opacity: 0.75
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: root.entries.length === 0
                text: KI18n.i18nc("@info", "No individual entry permissions.")
                wrapMode: Text.Wrap
                opacity: 0.65
            }
            Repeater {
                model: root.entries
                delegate: RowLayout {
                    id: entryRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: "document-encrypted"
                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                        implicitHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Controls.Label {
                            Layout.fillWidth: true
                            text: KI18n.i18nc("@label %1 program, %2 entry", "%1 · %2", entryRow.modelData.name, entryRow.modelData.item)
                            wrapMode: Text.Wrap
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            visible: entryRow.modelData.program !== entryRow.modelData.name
                            text: entryRow.modelData.program
                            wrapMode: Text.WrapAnywhere
                            opacity: 0.55
                            font: Kirigami.Theme.smallFont
                        }
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button %1 program, %2 entry", "Revoke %1 permission for %2", entryRow.modelData.name, entryRow.modelData.item)
                        icon.name: "edit-delete"
                        display: Controls.AbstractButton.IconOnly
                        Accessible.name: text
                        onClicked: root.revoke("entry", entryRow.modelData.program, entryRow.modelData.itemId)
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                }
            }
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Remembered search access")
    }
    FormCard.FormCard {
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@info", "Other programs you allowed to search the vault. KRunner and the KryptoPass CLI are trusted separately.")
                wrapMode: Text.Wrap
                opacity: 0.75
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: root.readers.length === 0
                text: KI18n.i18nc("@info", "No other program has search access.")
                wrapMode: Text.Wrap
                opacity: 0.65
            }
            Repeater {
                model: root.readers
                delegate: RowLayout {
                    id: readerRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: "system-search"
                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                        implicitHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Controls.Label {
                            Layout.fillWidth: true
                            text: readerRow.modelData.name
                            wrapMode: Text.Wrap
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            visible: readerRow.modelData.program !== readerRow.modelData.name
                            text: readerRow.modelData.program
                            wrapMode: Text.WrapAnywhere
                            opacity: 0.55
                            font: Kirigami.Theme.smallFont
                        }
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button %1 is a program name", "Revoke search access for %1", readerRow.modelData.name)
                        icon.name: "edit-delete"
                        display: Controls.AbstractButton.IconOnly
                        Accessible.name: text
                        onClicked: root.revoke("reader", readerRow.modelData.program, "")
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                }
            }
        }
    }
    FormCard.FormHeader {
        visible: root.neverSave.length > 0
        title: KI18n.i18nc("@title:group web sites", "Never save logins from")
    }
    FormCard.FormCard {
        visible: root.neverSave.length > 0

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: root.neverSave
                delegate: RowLayout {
                    id: siteRow
                    required property string modelData
                    readonly property string site: modelData.replace(/^https:\/\//, "")
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Controls.Label {
                        Layout.fillWidth: true
                        text: siteRow.site
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button %1 is a web site", "Offer to save logins from %1 again", siteRow.site)
                        icon.name: "edit-delete"
                        display: Controls.AbstractButton.IconOnly
                        Accessible.name: text
                        onClicked: root.revoke("neverSave", siteRow.modelData, "")
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                }
            }
        }
    }
}
