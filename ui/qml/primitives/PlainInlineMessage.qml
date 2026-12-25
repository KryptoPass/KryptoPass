import QtQuick
import org.kde.kirigami as Kirigami

// An inline message with text that comes from somewhere else, shown as it is: Kirigami's
// reads markup in `text`.
Kirigami.InlineMessage {
    property string plainText: ""

    text: plainText ? "<span>" + plainText.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/\n/g, "<br/>") + "</span>" : ""
    Accessible.name: plainText
}
