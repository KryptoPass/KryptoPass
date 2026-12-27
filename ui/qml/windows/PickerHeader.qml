import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ki18n

// The top of a PagePanel: the field that filters its rows, and the site.
RowLayout {
    id: root

    required property string site
    property bool searches: true
    // The rows that the arrows go through, without leaving the field.
    property ListView view: null
    // Before the site, while nothing is typed.
    property string note: ""
    property alias text: field.text
    property alias placeholderText: field.placeholderText
    property alias readOnly: field.readOnly
    property string accessibleName: placeholderText
    readonly property bool searching: field.activeFocus

    signal accepted

    function focusField() {
        field.forceActiveFocus();
    }

    spacing: Kirigami.Units.smallSpacing

    Kirigami.Icon {
        source: "org.kryptopass.desktop"
        implicitWidth: Kirigami.Units.iconSizes.smallMedium
        implicitHeight: implicitWidth
    }
    Controls.TextField {
        id: field
        Layout.fillWidth: true
        visible: root.searches
        placeholderText: KI18n.i18nc("@info:placeholder", "Search account")
        background: null
        Accessible.name: root.accessibleName

        Keys.onDownPressed: root.view?.incrementCurrentIndex()
        Keys.onUpPressed: root.view?.decrementCurrentIndex()
        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter)
                return;
            event.accepted = true;
            if (!event.isAutoRepeat)
                root.accepted();
        }
    }
    Controls.Label {
        Layout.fillWidth: true
        Layout.minimumHeight: field.implicitHeight
        visible: !root.searches
        text: root.site
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
        verticalAlignment: Text.AlignVCenter
    }
    Controls.Label {
        // Without room, the field and the site matter more.
        readonly property bool fits: root.width - implicitWidth - Math.min(address.implicitWidth, address.Layout.maximumWidth) > Kirigami.Units.gridUnit * 8
        Layout.rightMargin: Kirigami.Units.smallSpacing
        visible: text.length > 0 && field.text.length === 0 && fits
        text: root.note
        textFormat: Text.PlainText
        opacity: 0.6
    }
    // Always in view, whatever is typed.
    Controls.Label {
        id: address
        Layout.maximumWidth: Kirigami.Units.gridUnit * 11
        Layout.rightMargin: Kirigami.Units.smallSpacing
        visible: root.searches && field.placeholderText !== root.site
        text: root.site
        textFormat: Text.PlainText
        elide: Text.ElideMiddle
    }
}
