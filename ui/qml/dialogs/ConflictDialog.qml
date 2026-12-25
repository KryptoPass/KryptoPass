pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// Merges two diverging versions of an item: one side per difference. Concealed
// conflicts come with nothing selected, so the person has to look at both.
Controls.Dialog {
    id: root

    required property SecretStore storeAdapter
    readonly property var conflict: {
        const json = storeAdapter.controller.conflictJson;
        return json ? JSON.parse(json) : null;
    }
    readonly property var rows: conflict ? conflict.rows : []
    property var choices: ({})
    readonly property bool complete: rows.every(row => !!(choices[row.key] || row.suggested))

    parent: Controls.Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(640, parent.width - Kirigami.Units.gridUnit * 4)
    height: Math.min(implicitHeight, parent.height - Kirigami.Units.gridUnit * 4)
    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    title: KI18n.i18nc("@title:window", "Choose What to Keep")

    // Open while there is a conflict to choose for: a save that fails keeps the choices.
    onConflictChanged: {
        if (conflict) {
            open();
        } else {
            choices = {};
            close();
        }
    }

    function choose(key, side) {
        const updated = Object.assign({}, choices);
        updated[key] = side;
        choices = updated;
    }

    function chosen(row) {
        return choices[row.key] || row.suggested;
    }

    footer: Controls.DialogButtonBox {
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Cancel")
            enabled: !root.storeAdapter.controller.busy
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.RejectRole
        }
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Save Choice")
            enabled: root.complete && !root.storeAdapter.controller.busy
            // Not the accept role, which closes the dialog before the result is known.
            Controls.DialogButtonBox.buttonRole: Controls.DialogButtonBox.ActionRole
            onClicked: root.storeAdapter.controller.resolveConflict(JSON.stringify(root.choices))
        }
        onRejected: root.storeAdapter.controller.closeConflict()
    }

    contentItem: Controls.ScrollView {
        contentWidth: availableWidth

        ColumnLayout {
            width: parent.width
            spacing: Kirigami.Units.largeSpacing

            Controls.Label {
                Layout.fillWidth: true
                text: root.conflict ? root.conflict.title : ""
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.bold: true
            }

            Kirigami.InlineMessage {
                Layout.fillWidth: true
                visible: !!root.storeAdapter.controller.errorMessage && !root.storeAdapter.controller.busy
                type: Kirigami.MessageType.Error
                text: root.storeAdapter.controller.errorMessage
            }

            Repeater {
                model: root.rows

                ColumnLayout {
                    id: row

                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true

                        Kirigami.Heading {
                            Layout.fillWidth: true
                            level: 4
                            text: row.modelData.label
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Controls.Button {
                            visible: row.modelData.concealed
                            flat: true
                            icon.name: row.modelData.revealed ? "view-hidden" : "view-visible"
                            text: row.modelData.revealed ? KI18n.i18nc("@action:button", "Hide") : KI18n.i18nc("@action:button", "Show")
                            onClicked: root.storeAdapter.controller.toggleConflictValue(row.modelData.key)
                        }
                    }

                    Repeater {
                        model: [
                            {
                                side: "ours",
                                label: KI18n.i18nc("@label conflict side", "This computer"),
                                value: row.modelData.ours
                            },
                            {
                                side: "theirs",
                                label: KI18n.i18nc("@label conflict side", "Other device"),
                                value: row.modelData.theirs
                            }
                        ]

                        Controls.RadioButton {
                            id: choice

                            required property var modelData
                            Layout.fillWidth: true
                            checked: root.chosen(row.modelData) === modelData.side
                            onClicked: root.choose(row.modelData.key, modelData.side)
                            text: modelData.label
                            readonly property string shownValue: {
                                let value = modelData.value;
                                if (row.modelData.concealed && !row.modelData.revealed)
                                    value = "••••••••";
                                else if (!value)
                                    value = KI18n.i18nc("@label field value", "Empty");
                                return modelData.label + ": " + value;
                            }
                            Accessible.name: shownValue
                            // As it is: a button's text loses its “&” and may read markup.
                            contentItem: Controls.Label {
                                leftPadding: choice.mirrored ? 0 : choice.indicator.width + choice.spacing
                                rightPadding: choice.mirrored ? choice.indicator.width + choice.spacing : 0
                                text: choice.shownValue
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                verticalAlignment: Text.AlignVCenter
                                Accessible.ignored: true
                            }
                        }
                    }

                    Kirigami.Separator {
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }
}
