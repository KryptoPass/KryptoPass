pragma ComponentBehavior: Bound
import QtQuick
import org.kryptopass.desktop
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n

ColumnLayout {
    id: root

    property var detail: null
    property var recipients: []
    property var recipientKeys: []
    property bool revealed: false
    property var versionDetail: null
    property Item versionReturnItem: null
    readonly property SecretContentView contentView: contentLoader.item as SecretContentView
    readonly property var versions: Array.isArray(root.detail?.content?.fields?.history?.versions) ? root.detail.content.fields.history.versions : []
    readonly property bool hasHistory: !!root.detail?.content?.fields?.history
    readonly property bool wideLayout: root.width >= Kirigami.Units.gridUnit * 56
    readonly property bool bottomTwoColumns: root.wideLayout && root.hasHistory && root.recipients.length > 0

    signal revealToggled
    signal copyUsernameRequested
    signal copyPasswordRequested
    signal copyTotpRequested(bool next)
    signal copyFieldRequested(string field)
    signal copyUrlRequested(int index)
    signal revealFieldRequested(string field)
    signal qrRequested
    signal versionOpenRequested(int index)
    signal versionCloseRequested
    signal versionCopyRequested(string field)
    signal versionCopyUrlRequested(int index)
    signal versionRevealRequested

    spacing: Kirigami.Units.largeSpacing

    // Where a version was written; informative only, never a guarantee.
    function editedOnText(version) {
        switch (version?.editedOn) {
        case "this":
            return KI18n.i18nc("@info where a version was edited", "Edited on this computer");
        case "paired":
            return version.deviceName ? KI18n.i18nc("@info where a version was edited; %1 is a device name", "Edited on %1", version.deviceName) : KI18n.i18nc("@info where a version was edited", "Edited on a paired device");
        }
        return KI18n.i18nc("@info where a version was edited", "Edited on a removed device");
    }
    function formatVersionTime(timestamp) {
        const date = new Date(Number(timestamp) * 1000);
        return isNaN(date.getTime()) ? "" : date.toLocaleDateString(Qt.locale(), Locale.ShortFormat) + " " + date.toLocaleTimeString(Qt.locale(), Locale.LongFormat);
    }

    Loader {
        id: contentLoader
        Layout.fillWidth: true
        sourceComponent: EntryTypes.find(root.detail?.content?.kind)?.detail || null
    }

    Binding {
        target: root.contentView
        property: "fields"
        value: root.detail?.content?.fields || null
        when: !!root.contentView
    }
    Binding {
        target: root.contentView
        property: "entryId"
        value: root.detail?.id || ""
        when: !!root.contentView
    }
    Binding {
        target: root.contentView
        property: "revealed"
        value: root.revealed
        when: !!root.contentView
    }
    Binding {
        target: root.contentView
        property: "versionDetail"
        value: root.versionDetail
        when: !!root.contentView
    }

    Connections {
        target: root.contentView
        function onRevealToggled() {
            root.revealToggled();
        }
        function onCopyUsernameRequested() {
            root.copyUsernameRequested();
        }
        function onCopyPasswordRequested() {
            root.copyPasswordRequested();
        }
        function onCopyTotpRequested(next) {
            root.copyTotpRequested(next);
        }
        function onCopyFieldRequested(field) {
            root.copyFieldRequested(field);
        }
        function onCopyUrlRequested(index) {
            root.copyUrlRequested(index);
        }
        function onRevealFieldRequested(field) {
            root.revealFieldRequested(field);
        }
        function onQrRequested() {
            root.qrRequested();
        }
        function onVersionOpenRequested(index) {
            root.versionOpenRequested(index);
        }
        function onVersionCloseRequested() {
            root.versionCloseRequested();
        }
        function onVersionCopyRequested(field) {
            root.versionCopyRequested(field);
        }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: !!root.detail && !EntryTypes.find(root.detail.content?.kind)
        type: Kirigami.MessageType.Error
        text: KI18n.i18n("This item type cannot be shown.")
    }

    GridLayout {
        Layout.fillWidth: true
        columns: root.bottomTwoColumns ? 2 : 1
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing

        Controls.Frame {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.recipients.length > 0
            padding: Kirigami.Units.largeSpacing
            contentItem: ColumnLayout {
                spacing: Kirigami.Units.smallSpacing
                Controls.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: KI18n.i18nc("@title:group", "Who has access")
                    color: Kirigami.Theme.disabledTextColor
                }
                Repeater {
                    model: root.recipients
                    delegate: ColumnLayout {
                        id: recipientRow
                        required property string modelData
                        readonly property var recipientKey: root.recipientKeys.find(key => key.id.toUpperCase() === recipientRow.modelData.toUpperCase()) || null
                        readonly property string recipientName: recipientKey?.contactName || recipientKey?.title || recipientKey?.email || KI18n.i18nc("@label recipient", "Key unavailable")
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: Kirigami.Units.smallSpacing

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 2
                                Controls.Label {
                                    Layout.fillWidth: true
                                    text: recipientRow.recipientName
                                    textFormat: Text.PlainText
                                    wrapMode: Text.Wrap
                                }
                                Controls.Label {
                                    Layout.fillWidth: true
                                    visible: !!recipientRow.recipientKey?.email
                                    text: recipientRow.recipientKey?.email || ""
                                    textFormat: Text.PlainText
                                    color: Kirigami.Theme.disabledTextColor
                                    wrapMode: Text.WrapAnywhere
                                }
                            }
                            Controls.ToolButton {
                                id: recipientDetails
                                text: checked ? KI18n.i18nc("@action:button", "Hide Key Details") : KI18n.i18nc("@action:button", "View Key Details")
                                icon.name: checked ? "arrow-up" : "arrow-down"
                                display: Controls.AbstractButton.IconOnly
                                checkable: true
                                Accessible.name: KI18n.i18nc("@label label and value", "%1: %2", text, recipientRow.recipientName)
                                Controls.ToolTip.visible: hovered || visualFocus
                                Controls.ToolTip.text: text
                            }
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            visible: recipientDetails.checked
                            text: KI18n.i18n("OpenPGP fingerprint: %1", recipientRow.modelData)
                            textFormat: Text.PlainText
                            font.family: Kirigami.Theme.fixedWidthFont.family
                            wrapMode: Text.WrapAnywhere
                            color: Kirigami.Theme.disabledTextColor
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.hasHistory
            spacing: Kirigami.Units.largeSpacing

            // Only when there is something to restore: an empty card just takes room.
            Controls.Frame {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.hasHistory && root.versions.length > 0
                padding: Kirigami.Units.largeSpacing
                contentItem: ColumnLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        text: KI18n.i18nc("@title:group", "Previous versions")
                        color: Kirigami.Theme.disabledTextColor
                        wrapMode: Text.Wrap
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        visible: root.versions.length === 0
                        text: KI18n.i18n("There are no previous versions yet. They are kept when you update this login's data.")
                        color: Kirigami.Theme.disabledTextColor
                        wrapMode: Text.Wrap
                    }
                    Repeater {
                        model: root.versions
                        delegate: RowLayout {
                            id: versionRow
                            required property var modelData
                            Layout.fillWidth: true
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 0
                                Controls.Label {
                                    Layout.fillWidth: true
                                    text: KI18n.i18nc("@title", "Previous Version")
                                    wrapMode: Text.Wrap
                                }
                                Controls.Label {
                                    Layout.fillWidth: true
                                    text: KI18n.i18nc("@label two parts of a subtitle", "%1 · %2", root.formatVersionTime(versionRow.modelData.at), root.editedOnText(versionRow.modelData))
                                    color: Kirigami.Theme.disabledTextColor
                                    wrapMode: Text.Wrap
                                }
                            }
                            Controls.Button {
                                id: versionOpenButton
                                text: KI18n.i18nc("@action:button previous version", "View")
                                Accessible.name: KI18n.i18n("View the previous version from %1", root.formatVersionTime(versionRow.modelData.at))
                                onClicked: {
                                    root.versionReturnItem = versionOpenButton;
                                    root.versionOpenRequested(versionRow.modelData.index);
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    VersionDialog {
        id: versionDialog
        versionDetail: root.versionDetail
        versions: root.versions
        currentTitle: root.detail?.title || ""
        onRevealRequested: root.versionRevealRequested()
        onCopyRequested: function (field) {
            root.versionCopyRequested(field);
        }
        onCopyUrlRequested: function (index) {
            root.versionCopyUrlRequested(index);
        }
        onOpenVersionRequested: function (index) {
            root.versionOpenRequested(index);
        }
        onVersionClosed: {
            root.versionCloseRequested();
            Qt.callLater(function () {
                if (root.versionReturnItem)
                    root.versionReturnItem.forceActiveFocus();
            });
        }
    }
}
