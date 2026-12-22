pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// KRunner plugin: activation, results, allowed actions and caller whitelist.
FormCard.FormCardPage {
    id: root

    required property Backend.KRunnerSettingsController controller
    readonly property var allowedCallers: Array.from(controller.allowedCallers)

    readonly property var priorityOptions: [
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Lowest (0)"),
            value: 0
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Low (30)"),
            value: 30
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Moderate (50)"),
            value: 50
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "High (70)"),
            value: 70
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Highest (100)"),
            value: 100
        }
    ]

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

    FormCard.FormSectionText {
        text: KI18n.i18nc("@info", "Type kp followed by the name of an item in KRunner. KryptoPass asks for approval before copying a secret unless you already allowed it until locking the vault.")
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Integration")
    }
    FormCard.FormCard {
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Enable KRunner integration")
            description: KI18n.i18nc("@info", "When off, KryptoPass ignores all KRunner searches and copy requests.")
            checked: root.controller.enabled
            onToggled: root.controller.setEnabled(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormComboBoxDelegate {
            text: KI18n.i18nc("@label:listbox", "Result priority")
            description: KI18n.i18nc("@info", "Category relevance in KRunner. Highest places KryptoPass above other result groups; lower values make it less intrusive.")
            model: root.priorityOptions
            textRole: "text"
            valueRole: "value"
            currentIndex: Math.max(0, root.priorityOptions.findIndex(option => option.value === root.controller.categoryRelevance))
            onActivated: root.controller.setCategoryRelevance(currentValue)
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Results")
    }
    FormCard.FormCard {
        FormCard.FormSpinBoxDelegate {
            label: KI18n.i18nc("@label spinbox", "Maximum results")
            description: KI18n.i18nc("@info", "How many matching items KRunner shows at once.")
            from: 1
            to: 50
            value: root.controller.maxResults
            onValueModified: root.controller.setMaxResults(value)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Show all items when only kp is typed")
            description: KI18n.i18nc("@info", "When off, type at least part of an item name before results appear.")
            checked: root.controller.showAllOnEmptyQuery
            onToggled: root.controller.setShowAllOnEmptyQuery(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Search by folder")
            description: KI18n.i18nc("@info", "Also finds the items inside folders whose name matches.")
            checked: root.controller.searchFolders
            onToggled: root.controller.setSearchFolders(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Search by item type")
            description: KI18n.i18nc("@info", "Also finds every item of a matching type, such as Login.")
            checked: root.controller.searchKinds
            onToggled: root.controller.setSearchKinds(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Show username and website in results")
            description: KI18n.i18nc("@info", "Uses only item metadata; secrets are never shown.")
            checked: root.controller.showDetails
            onToggled: root.controller.setShowDetails(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Show a notification after copying")
            description: KI18n.i18nc("@info", "Confirms the copy or explains why it could not be done after KRunner closes.")
            checked: root.controller.notifyOnCopy
            onToggled: root.controller.setNotifyOnCopy(checked)
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Allowed actions")
    }
    FormCard.FormCard {
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Copy passwords")
            description: KI18n.i18nc("@info", "Offer the password copy action for items that have one.")
            checked: root.controller.copyPassword
            onToggled: root.controller.setCopyPassword(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Copy usernames")
            description: KI18n.i18nc("@info", "Offer the username copy action for items that have one.")
            checked: root.controller.copyUsername
            onToggled: root.controller.setCopyUsername(checked)
        }
        FormCard.FormDelegateSeparator {}
        FormCard.FormSwitchDelegate {
            text: KI18n.i18nc("@option:check", "Copy verification codes (TOTP)")
            description: KI18n.i18nc("@info", "Offer the current TOTP code action for items configured with one.")
            checked: root.controller.copyTotp
            onToggled: root.controller.setCopyTotp(checked)
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Allowed programs")
    }
    FormCard.FormCard {
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@info", "Only these programs may search the vault through KRunner or ask KryptoPass to copy a field. Paths are matched against each process's real executable.")
                wrapMode: Text.Wrap
            }
            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: root.allowedCallers.length === 0
                type: Kirigami.MessageType.Warning
                text: KI18n.i18nc("@info", "The list is empty, so every KRunner request will be rejected.")
            }
            Repeater {
                model: root.allowedCallers
                delegate: RowLayout {
                    id: callerRow
                    required property string modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: "application-x-executable"
                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                        implicitHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: callerRow.modelData
                        wrapMode: Text.WrapAnywhere
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button %1 is a program path", "Remove %1", callerRow.modelData)
                        icon.name: "edit-delete"
                        display: Controls.AbstractButton.IconOnly
                        Accessible.name: text
                        onClicked: root.controller.removeAllowedCaller(callerRow.modelData)
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing

                Controls.Button {
                    icon.name: "list-add"
                    text: KI18n.i18nc("@action:button", "Add Program…")
                    onClicked: callerDialog.open()
                }
                Controls.Button {
                    icon.name: "edit-undo"
                    text: KI18n.i18nc("@action:button", "Restore Default Programs")
                    onClicked: root.controller.resetAllowedCallers()
                }
                Item {
                    Layout.fillWidth: true
                }
            }
        }
    }

    FormCard.FormHeader {
        title: KI18n.i18nc("@title:group", "Reset")
    }
    FormCard.FormCard {
        FormCard.FormButtonDelegate {
            icon.name: "edit-undo"
            text: KI18n.i18nc("@action:button", "Restore KRunner Defaults")
            description: KI18n.i18nc("@info", "Resets the plugin state, results, actions and allowed programs.")
            onClicked: root.controller.resetToDefaults()
        }
    }

    Dialogs.FileDialog {
        id: callerDialog
        title: KI18n.i18nc("@title:window", "Choose Allowed Program")
        fileMode: Dialogs.FileDialog.OpenFile
        onAccepted: {
            const path = decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, ""));
            root.controller.addAllowedCaller(path);
        }
    }
}
