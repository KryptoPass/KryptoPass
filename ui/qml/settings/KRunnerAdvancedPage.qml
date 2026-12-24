pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.formcard as FormCard
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// The KRunner options that hardly anyone needs, one level below its page.
FormCard.FormCardPage {
    id: root

    required property Backend.KRunnerSettingsController controller
    readonly property var allowedCallers: Array.from(controller.allowedCallers)
    readonly property var priorityOptions: [
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Lowest"),
            value: 0
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Low"),
            value: 30
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Medium"),
            value: 50
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "High"),
            value: 70
        },
        {
            text: KI18n.i18nc("@item:inlistbox KRunner priority", "Highest"),
            value: 100
        }
    ]

    title: KI18n.i18nc("@title:window", "Advanced KRunner Settings")

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 2
        Layout.rightMargin: Kirigami.Units.largeSpacing * 2
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        visible: !!root.controller.errorMessage
        type: Kirigami.MessageType.Error
        text: root.controller.errorMessage
    }

    FormCard.FormCard {
        Layout.topMargin: Kirigami.Units.largeSpacing

        FormCard.FormComboBoxDelegate {
            text: KI18n.i18nc("@label:listbox", "Result priority")
            description: KI18n.i18nc("@info", "Position among the other KRunner results.")
            model: root.priorityOptions
            textRole: "text"
            valueRole: "value"
            currentIndex: Math.max(0, root.priorityOptions.findIndex(option => option.value === root.controller.categoryRelevance))
            onActivated: root.controller.setCategoryRelevance(currentValue)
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
                text: KI18n.i18nc("@info", "Only these programs can use the KRunner search.")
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
                        icon.name: "list-remove"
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
