pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ki18n

ColumnLayout {
    id: root
    required property KeyStore keyStore
    required property KeyOperationDialog operationDialog
    property bool addressBookVisible: false
    /// Other people's keys not yet grouped under a person.
    readonly property var unassigned: keyStore.entries.filter(key => !key.own && !keyStore.catalog.people?.[key.meta.person])
    function addPerson() {
        personEditor.personId = "";
        personEditor.chosen = [];
        name.text = "";
        personEditor.saving = false;
        root.keyStore.controller.clearOperationError();
        personEditor.open();
    }
    // Popups live in the overlay; this holder keeps them out of the layout.
    Item {
        visible: false
        Controls.Dialog {
            id: personEditor
            property string personId: ""
            property bool saving: false
            /// Fingerprints picked for a new person; a person starts with at least one key.
            property var chosen: []
            parent: Controls.Overlay.overlay
            anchors.centerIn: parent
            width: Math.min(parent.width - Kirigami.Units.largeSpacing * 2, Kirigami.Units.gridUnit * 28)
            modal: true
            title: personId ? KI18n.i18nc("@title:window", "Rename Person") : KI18n.i18nc("@title:window", "Add Person")
            standardButtons: Controls.Dialog.Save | Controls.Dialog.Cancel
            footer: Controls.DialogButtonBox {
                standardButtons: Controls.Dialog.Save | Controls.Dialog.Cancel
                onAccepted: personEditor.save()
                onRejected: personEditor.close()
            }
            closePolicy: Controls.Popup.NoAutoClose
            onOpened: standardButton(Controls.Dialog.Save).enabled = Qt.binding(() => !!name.text.trim() && (!!personId || chosen.length > 0) && !root.keyStore.controller.busy)
            function save() {
                saving = true;
                root.keyStore.editCatalog({
                    action: "person",
                    id: personId || null,
                    name: name.text,
                    keys: personId ? [] : chosen
                });
            }
            contentItem: ColumnLayout {
                Controls.TextField {
                    id: name
                    Layout.fillWidth: true
                    maximumLength: 160
                    placeholderText: KI18n.i18nc("@info:placeholder", "Person's name")
                    Accessible.name: placeholderText
                }
                Controls.Label {
                    visible: !personEditor.personId
                    text: root.unassigned.length ? KI18n.i18nc("@label", "Keys") : KI18n.i18n("No keys without a person. Import their public key first.")
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                Controls.ScrollView {
                    visible: !personEditor.personId && root.unassigned.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(keyChoices.implicitHeight, Kirigami.Units.gridUnit * 12)
                    contentWidth: availableWidth
                    clip: true
                    ColumnLayout {
                        id: keyChoices
                        width: parent.width
                        spacing: 0
                        Repeater {
                            model: root.unassigned
                            delegate: Controls.CheckDelegate {
                                required property var modelData
                                Layout.fillWidth: true
                                text: modelData.email ? modelData.title + " · " + modelData.email : modelData.title
                                checked: personEditor.chosen.includes(modelData.id)
                                onToggled: personEditor.chosen = checked ? personEditor.chosen.concat([modelData.id]) : personEditor.chosen.filter(id => id !== modelData.id)
                            }
                        }
                    }
                }
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: !!root.keyStore.controller.operationError
                    text: root.keyStore.controller.operationError
                    type: Kirigami.MessageType.Error
                }
            }
        }
        Controls.Dialog {
            id: removePerson
            property string personId: ""
            parent: Controls.Overlay.overlay
            anchors.centerIn: parent
            width: Math.min(parent.width - Kirigami.Units.largeSpacing * 2, Kirigami.Units.gridUnit * 28)
            title: KI18n.i18nc("@title:window", "Remove Person from KryptoPass")
            modal: true
            standardButtons: Controls.Dialog.Ok | Controls.Dialog.Cancel
            contentItem: Controls.Label {
                text: KI18n.i18n("Their keys stay in the keyring, without an assigned person and without your verifications.")
                wrapMode: Text.Wrap
            }
            onAccepted: root.keyStore.editCatalog({
                action: "removePerson",
                id: personId
            })
        }
    }
    Connections {
        target: root.keyStore.controller
        function onCatalogSaved() {
            if (personEditor.saving) {
                personEditor.saving = false;
                personEditor.close();
            }
        }
        function onOperationFailed() {
            personEditor.saving = false;
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Add Person…")
            icon.name: "list-add-user"
            enabled: !root.keyStore.controller.busy
            onClicked: root.addPerson()
        }
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Import Public Key…")
            icon.name: "document-import"
            enabled: !root.keyStore.controller.busy
            onClicked: root.operationDialog.openFor("import")
        }
        Item {
            Layout.fillWidth: true
        }
        Controls.Button {
            text: root.addressBookVisible ? KI18n.i18nc("@action:button", "Back to People") : KI18n.i18nc("@action:button", "KDE Address Book…")
            icon.name: root.addressBookVisible ? "go-previous" : "view-pim-contacts"
            onClicked: root.addressBookVisible = !root.addressBookVisible
        }
    }
    KeyAddressBook {
        visible: root.addressBookVisible
        Layout.fillWidth: true
        Layout.fillHeight: true
        keyStore: root.keyStore
        operationDialog: root.operationDialog
    }
    Controls.ScrollView {
        id: peopleScroll
        visible: !root.addressBookVisible
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth
        contentHeight: peopleList.implicitHeight
        clip: true
        ColumnLayout {
            id: peopleList
            width: peopleScroll.availableWidth
            spacing: 0
            Repeater {
                model: root.keyStore.personEntries.filter(entry => entry.isPerson)
                delegate: Controls.ItemDelegate {
                    id: personRow
                    required property var modelData
                    Layout.fillWidth: true
                    Accessible.name: modelData.title
                    onClicked: {
                        root.keyStore.scope = "contacts";
                        root.keyStore.query = "";
                        root.keyStore.selectedId = modelData.id;
                        root.keyStore.contactsOverviewVisible = false;
                    }
                    contentItem: RowLayout {
                        Kirigami.Icon {
                            source: "user-identity"
                            implicitWidth: Kirigami.Units.iconSizes.smallMedium
                            implicitHeight: implicitWidth
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            text: personRow.modelData.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                        }
                        Controls.Label {
                            text: personRow.modelData.email
                            opacity: 0.7
                        }
                        Controls.ToolButton {
                            icon.name: "overflow-menu"
                            display: Controls.AbstractButton.IconOnly
                            text: KI18n.i18nc("@action:button", "Person Actions")
                            enabled: !root.keyStore.controller.busy
                            onClicked: personMenu.popup()
                            Controls.ToolTip.visible: hovered
                            Controls.ToolTip.text: text
                            Controls.Menu {
                                id: personMenu
                                Controls.MenuItem {
                                    text: KI18n.i18nc("@action:inmenu", "Rename…")
                                    icon.name: "edit-rename"
                                    onTriggered: {
                                        personEditor.personId = personRow.modelData.personId;
                                        personEditor.chosen = [];
                                        name.text = personRow.modelData.title;
                                        personEditor.saving = false;
                                        root.keyStore.controller.clearOperationError();
                                        personEditor.open();
                                    }
                                }
                                Controls.MenuItem {
                                    text: KI18n.i18nc("@action:inmenu", "Remove Person…")
                                    icon.name: "list-remove-user"
                                    onTriggered: {
                                        removePerson.personId = personRow.modelData.personId;
                                        removePerson.open();
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Kirigami.PlaceholderMessage {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit * 3
                visible: !root.keyStore.people.length
                icon.name: "system-users"
                text: KI18n.i18nc("@title placeholder", "No people")
                explanation: root.unassigned.length ? KI18n.i18n("Group the public keys of someone you know under their name.") : KI18n.i18n("Import someone's public key to add them.")
                helpfulAction: root.unassigned.length ? addPersonAction : importAction
            }
        }
    }
    Kirigami.Action {
        id: addPersonAction
        text: KI18n.i18nc("@action:button", "Add Person…")
        icon.name: "list-add-user"
        enabled: !root.keyStore.controller.busy
        onTriggered: root.addPerson()
    }
    Kirigami.Action {
        id: importAction
        text: KI18n.i18nc("@action:button", "Import Public Key…")
        icon.name: "document-import"
        enabled: !root.keyStore.controller.busy
        onTriggered: root.operationDialog.openFor("import")
    }
}
