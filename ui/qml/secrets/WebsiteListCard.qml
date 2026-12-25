pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

Controls.Frame {
    id: root

    required property var urls
    property string heading: KI18n.i18nc("@title:group", "Websites")
    property string badge: ""

    readonly property var websiteUrls: Array.isArray(urls) ? urls.map(value => String(value || "")) : []

    signal copyUrlRequested(int index)

    function safeWebUrl(value) {
        const candidate = String(value || "").trim();
        if (!candidate || /[\u0000-\u0020]/.test(candidate))
            return "";
        const match = /^https?:\/\/([^/?#\s]+)(?:[/?#][^\s]*)?$/i.exec(candidate);
        return match && match[1] ? candidate : "";
    }

    padding: Kirigami.Units.largeSpacing
    contentItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.largeSpacing
            Controls.Label {
                text: root.heading
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
            }
            FieldBadge {
                Layout.alignment: Qt.AlignVCenter
                text: root.badge
            }
            Item {
                Layout.fillWidth: true
            }
        }
        Repeater {
            model: root.websiteUrls
            delegate: ColumnLayout {
                id: websiteDelegate
                required property string modelData
                required property int index
                readonly property string webUrl: root.safeWebUrl(modelData)
                // The text goes first: the extractor loses it after a regular expression.
                readonly property string domain: !webUrl ? KI18n.i18n("Invalid link") : webUrl.replace(/^https?:\/\//i, "").split(/[/?#]/)[0]
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Kirigami.Units.smallSpacing
                        Controls.Label {
                            Layout.fillWidth: true
                            text: websiteDelegate.domain
                            textFormat: Text.PlainText
                            elide: Text.ElideMiddle
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            text: websiteDelegate.modelData
                            textFormat: Text.PlainText
                            color: Kirigami.Theme.disabledTextColor
                            elide: Text.ElideMiddle
                            Accessible.name: websiteDelegate.modelData
                        }
                    }
                    Controls.ToolButton {
                        id: openWebsiteButton
                        text: KI18n.i18nc("@action:button", "Open Website")
                        icon.name: "external-link-symbolic"
                        display: Controls.AbstractButton.IconOnly
                        enabled: !!websiteDelegate.webUrl
                        Accessible.name: KI18n.i18n("Open %1 in the browser", websiteDelegate.domain)
                        Accessible.description: websiteDelegate.modelData
                        onClicked: Qt.openUrlExternally(websiteDelegate.webUrl)
                        PlainToolTip {
                            visible: openWebsiteButton.hovered || openWebsiteButton.visualFocus
                            delay: 0
                            plainText: websiteDelegate.modelData
                        }
                    }
                    Controls.ToolButton {
                        text: KI18n.i18nc("@action:button", "Copy Website")
                        icon.name: "edit-copy"
                        display: Controls.AbstractButton.IconOnly
                        enabled: !!websiteDelegate.modelData
                        Accessible.name: KI18n.i18nc("@action:button %1 is a field name", "Copy %1", websiteDelegate.domain)
                        Accessible.description: websiteDelegate.modelData
                        onClicked: root.copyUrlRequested(websiteDelegate.index)
                        Controls.ToolTip.visible: hovered || visualFocus
                        Controls.ToolTip.text: text
                    }
                }
                Kirigami.Separator {
                    Layout.fillWidth: true
                    visible: websiteDelegate.index < root.websiteUrls.length - 1
                }
            }
        }
        Controls.Label {
            Layout.fillWidth: true
            visible: root.websiteUrls.length === 0
            text: KI18n.i18n("No websites")
            wrapMode: Text.Wrap
        }
    }
}
