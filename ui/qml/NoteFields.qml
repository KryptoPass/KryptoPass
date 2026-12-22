pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

SecretFields {
    id: root

    property string value: ""

    onValueChanged: edited()

    function loadFields(fields) {
        const loadedValue = fields.value || "";
        value = loadedValue;
        contentEditor.resetSource(loadedValue);
    }

    function currentFields() {
        return {
            value: value
        };
    }
    function clearFields() {
        value = "";
        contentEditor.clearSensitiveState();
    }

    spacing: Kirigami.Units.smallSpacing

    Controls.Label {
        Layout.fillWidth: true
        text: KI18n.i18nc("@title:group", "Content")
        font.weight: Font.DemiBold
    }
    MarkdownEditor {
        id: contentEditor
        objectName: "markdownEditor"
        objectNamePrefix: "markdown"
        Layout.fillWidth: true
        editorMinimumHeight: Kirigami.Units.gridUnit * 9
        accessibleName: KI18n.i18n("Markdown content of the secure note")
        placeholderText: KI18n.i18nc("@info:placeholder", "Write the content you want to store encrypted.")
        onSourceTextEdited: text => root.value = text
    }
}
