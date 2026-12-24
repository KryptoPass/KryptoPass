pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

SecretFields {
    id: root
    objectName: "identityDocumentsEditor"

    property string firstName: ""
    property string lastName: ""
    property var documents: []
    property var emails: []
    property var phones: []
    property string address: ""
    property string notes: ""
    readonly property int maximumDocuments: 100

    spacing: Kirigami.Units.largeSpacing

    onFirstNameChanged: edited()
    onLastNameChanged: edited()
    onDocumentsChanged: edited()
    onEmailsChanged: edited()
    onPhonesChanged: edited()
    onAddressChanged: edited()
    onNotesChanged: edited()

    function createDocumentId() {
        const bytes = [];
        for (let index = 0; index < 16; ++index)
            bytes.push(Math.floor(Math.random() * 256));
        bytes[6] = (bytes[6] & 0x0f) | 0x40;
        bytes[8] = (bytes[8] & 0x3f) | 0x80;
        const hex = bytes.map(value => (value < 16 ? "0" : "") + value.toString(16));
        return hex.slice(0, 4).join("") + "-" + hex.slice(4, 6).join("") + "-" + hex.slice(6, 8).join("") + "-" + hex.slice(8, 10).join("") + "-" + hex.slice(10, 16).join("");
    }

    function addDocument() {
        if (documentModel.count >= maximumDocuments)
            return;
        documentModel.append({
            documentId: createDocumentId(),
            documentType: "",
            number: "",
            country: "",
            expires: ""
        });
        syncDocuments();
        Qt.callLater(function () {
            const document = documentRepeater.itemAt(documentRepeater.count - 1);
            if (document)
                document.focusTypeField();
        });
    }

    function updateDocument(index, key, value) {
        if (index < 0 || index >= documentModel.count)
            return;
        if (["documentType", "number", "country", "expires"].indexOf(key) < 0)
            return;
        documentModel.setProperty(index, key, value);
        syncDocuments();
    }

    function removeDocument(index) {
        if (index < 0 || index >= documentModel.count)
            return;
        documentModel.remove(index);
        syncDocuments();
    }

    function moveDocument(index, delta) {
        const target = index + delta;
        if (index < 0 || index >= documentModel.count || target < 0 || target >= documentModel.count)
            return;
        documentModel.move(index, target, 1);
        syncDocuments();
    }

    function syncDocuments() {
        const next = [];
        for (let index = 0; index < documentModel.count; ++index) {
            const document = documentModel.get(index);
            next.push({
                id: document.documentId,
                documentType: document.documentType,
                number: document.number,
                country: document.country,
                expires: document.expires
            });
        }
        documents = next;
    }

    function loadFields(fields) {
        firstName = String(fields.firstName || "");
        lastName = String(fields.lastName || "");
        const normalizedDocuments = (Array.isArray(fields.documents) ? fields.documents : []).map(document => ({
                    id: String(document.id || createDocumentId()),
                    documentType: String(document.documentType || ""),
                    number: String(document.number || ""),
                    country: String(document.country || ""),
                    expires: String(document.expires || "")
                }));
        documentModel.clear();
        for (const document of normalizedDocuments) {
            documentModel.append({
                documentId: document.id,
                documentType: document.documentType,
                number: document.number,
                country: document.country,
                expires: document.expires
            });
        }
        documents = normalizedDocuments;
        emails = (Array.isArray(fields.emails) ? fields.emails : []).map(value => String(value || ""));
        phones = (Array.isArray(fields.phones) ? fields.phones : []).map(value => String(value || ""));
        address = String(fields.address || "");
        notes = String(fields.notes || "");
        notesEditor.resetSource(notes);
    }

    function currentFields() {
        return {
            firstName: firstName,
            lastName: lastName,
            documents: documents.map(document => ({
                        id: document.id,
                        documentType: document.documentType,
                        number: document.number,
                        country: document.country,
                        expires: document.expires
                    })),
            emails: emails.slice(),
            phones: phones.slice(),
            address: address,
            notes: notes
        };
    }

    function clearFields() {
        loadFields({});
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing

        Controls.Label {
            Layout.fillWidth: true
            text: KI18n.i18nc("@label", "Name")
            font.weight: Font.DemiBold
        }
        GridLayout {
            Layout.fillWidth: true
            columns: width >= Kirigami.Units.gridUnit * 34 ? 2 : 1
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.largeSpacing
            SecretInput {
                Layout.fillWidth: true
                label: KI18n.i18nc("@label", "Name")
                value: root.firstName
                onValueEdited: function (value) {
                    root.firstName = value;
                }
            }
            SecretInput {
                Layout.fillWidth: true
                label: KI18n.i18nc("@label:textbox", "Last name")
                value: root.lastName
                onValueEdited: function (value) {
                    root.lastName = value;
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@title:group", "Documents")
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }
            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18n("Store only the data you need to have at hand.")
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
            }
            ListModel {
                id: documentModel
            }
            Repeater {
                id: documentRepeater
                model: documentModel
                delegate: Controls.Frame {
                    id: documentFrame
                    required property int index
                    required property string documentId
                    required property string documentType
                    required property string number
                    required property string country
                    required property string expires
                    Layout.fillWidth: true
                    padding: Kirigami.Units.largeSpacing

                    function focusTypeField() {
                        documentTypeField.forceActiveFocus();
                    }
                    contentItem: ColumnLayout {
                        spacing: Kirigami.Units.smallSpacing
                        RowLayout {
                            Layout.fillWidth: true
                            Controls.Label {
                                Layout.fillWidth: true
                                text: KI18n.i18nc("@title", "Document %1", documentFrame.index + 1)
                                font.weight: Font.Medium
                            }
                            Controls.ToolButton {
                                text: KI18n.i18nc("@action:button", "Move Document Up")
                                icon.name: "arrow-up"
                                display: Controls.AbstractButton.IconOnly
                                enabled: documentFrame.index > 0
                                Accessible.name: text
                                onClicked: root.moveDocument(documentFrame.index, -1)
                                Controls.ToolTip.visible: hovered || visualFocus
                                Controls.ToolTip.text: text
                            }
                            Controls.ToolButton {
                                text: KI18n.i18nc("@action:button", "Move Document Down")
                                icon.name: "arrow-down"
                                display: Controls.AbstractButton.IconOnly
                                enabled: documentFrame.index < documentModel.count - 1
                                Accessible.name: text
                                onClicked: root.moveDocument(documentFrame.index, 1)
                                Controls.ToolTip.visible: hovered || visualFocus
                                Controls.ToolTip.text: text
                            }
                            Controls.ToolButton {
                                text: KI18n.i18nc("@action:button", "Remove Document %1", documentFrame.index + 1)
                                icon.name: "edit-delete"
                                display: Controls.AbstractButton.IconOnly
                                Accessible.name: text
                                onClicked: root.removeDocument(documentFrame.index)
                                Controls.ToolTip.visible: hovered || visualFocus
                                Controls.ToolTip.text: text
                            }
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: width >= Kirigami.Units.gridUnit * 34 ? 2 : 1
                            columnSpacing: Kirigami.Units.largeSpacing
                            rowSpacing: Kirigami.Units.largeSpacing
                            SecretInput {
                                id: documentTypeField
                                Layout.fillWidth: true
                                label: KI18n.i18nc("@label:textbox", "Document type")
                                value: documentFrame.documentType
                                onValueEdited: function (value) {
                                    root.updateDocument(documentFrame.index, "documentType", value);
                                }
                            }
                            SecretInput {
                                Layout.fillWidth: true
                                label: KI18n.i18nc("@label:textbox document", "Number")
                                value: documentFrame.number
                                concealed: true
                                onValueEdited: function (value) {
                                    root.updateDocument(documentFrame.index, "number", value);
                                }
                            }
                            SecretInput {
                                Layout.fillWidth: true
                                label: KI18n.i18nc("@label:textbox", "Country or region")
                                value: documentFrame.country
                                onValueEdited: function (value) {
                                    root.updateDocument(documentFrame.index, "country", value);
                                }
                            }
                            SecretInput {
                                Layout.fillWidth: true
                                label: KI18n.i18nc("@label:textbox", "Expiration date")
                                value: documentFrame.expires
                                placeholderText: KI18n.i18nc("@info:placeholder", "Optional date")
                                onValueEdited: function (value) {
                                    root.updateDocument(documentFrame.index, "expires", value);
                                }
                            }
                        }
                    }
                }
            }
            Controls.Button {
                text: KI18n.i18nc("@action:button", "Add Document")
                icon.name: "list-add"
                enabled: documentModel.count < root.maximumDocuments
                onClicked: root.addDocument()
            }
        }

        StringListEditor {
            objectName: "identityEmailsEditor"
            Layout.fillWidth: true
            label: KI18n.i18nc("@title:group", "Emails")
            inputLabel: KI18n.i18nc("@label:textbox", "Email")
            addLabel: KI18n.i18nc("@action:button", "Add Email")
            maximumValues: 100
            values: root.emails
            onValuesEdited: function (values) {
                root.emails = values;
            }
        }
        StringListEditor {
            objectName: "identityPhonesEditor"
            Layout.fillWidth: true
            label: KI18n.i18nc("@title:group", "Phones")
            inputLabel: KI18n.i18nc("@label:textbox", "Phone")
            addLabel: KI18n.i18nc("@action:button", "Add Phone")
            maximumValues: 100
            values: root.phones
            onValuesEdited: function (values) {
                root.phones = values;
            }
        }
        SecretInput {
            Layout.fillWidth: true
            label: KI18n.i18nc("@label:textbox postal address", "Address")
            value: root.address
            multiline: true
            onValueEdited: function (value) {
                root.address = value;
            }
        }
        NotesEditor {
            id: notesEditor
            Layout.fillWidth: true
            onSourceTextEdited: value => root.notes = value
        }
    }
}
