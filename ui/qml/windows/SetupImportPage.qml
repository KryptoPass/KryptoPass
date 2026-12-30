pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// First run: the file exported from another manager, then what is in it. Only the
// counts stay here. The passwords are dropped once counted and read again when there
// is a vault to put them in.
ColumnLayout {
    id: root

    required property var controller
    /// Entry of the importer catalog, which says everything this page shows of it.
    property var importer: null

    property url file: ""
    /// Counts of the file, as `summaryJson` of the controller; null until it is read.
    property var summary: null
    property string summaryJson: ""
    property var notes: []
    property bool detailsExpanded: false
    /// This page asked for the review that is running, not the import window.
    property bool reading: false
    readonly property string problem: file.toString() && !summary && !reading ? controller?.errorMessage || controller?.status || "" : ""
    readonly property var losses: notes.filter(note => note.loss)
    readonly property var conversions: notes.filter(note => !note.loss)
    readonly property var guide: importer?.exportGuide || null
    readonly property real cardPadding: Kirigami.Units.largeSpacing * 2

    signal backRequested
    signal handbookRequested(string section)
    signal laterRequested
    signal accepted

    spacing: Kirigami.Units.largeSpacing

    function clear() {
        file = "";
        summary = null;
        summaryJson = "";
        notes = [];
        detailsExpanded = false;
        if (reading)
            controller.clearSensitiveState();
        reading = false;
    }

    function chooseFile(url) {
        if (!importer || !controller || controller.busy)
            return;
        clear();
        file = url;
        reading = true;
        controller.review(url, importer.id);
        // A refused file fails without starting to read.
        if (!controller.busy)
            finishReading();
    }

    function finishReading() {
        if (!reading)
            return;
        if (controller.reviewed) {
            summaryJson = controller.summaryJson;
            summary = JSON.parse(summaryJson);
            notes = JSON.parse(controller.warningsJson || "[]");
            controller.clearSensitiveState();
        }
        reading = false;
    }

    /// First local file of a drop; see BackupWindow for the Wayland portal case.
    function droppedFileUrl(event) {
        const isFile = value => /^file:\/\//i.test(value);
        const fromList = text => (text || "").split(/\r?\n/).map(line => line.replace(/\0/g, "").trim()).find(line => isFile(line)) || "";
        for (const url of event.urls || []) {
            if (isFile(url.toString()))
                return url.toString();
        }
        for (const format of ["application/x-kde4-urilist", "text/x-moz-url", "text/uri-list"]) {
            if (!event.formats.includes(format))
                continue;
            const found = fromList(event.getDataAsString(format));
            if (found)
                return found;
        }
        return fromList(event.text);
    }

    function fileName(url) {
        const parts = decodeURIComponent(url.toString().replace(/^file:\/\//, "")).split("/");
        return parts[parts.length - 1];
    }

    Connections {
        target: root.controller
        function onBusyChanged() {
            // The result arrives right after, in the same turn.
            if (!root.controller.busy)
                Qt.callLater(root.finishReading);
        }
    }

    Kirigami.Icon {
        Layout.alignment: Qt.AlignHCenter
        visible: !!root.summary
        source: "checkmark"
        color: Kirigami.Theme.positiveTextColor
        isMask: true
        implicitWidth: Kirigami.Units.iconSizes.huge
        implicitHeight: Kirigami.Units.iconSizes.huge
    }
    EntryIcon {
        Layout.alignment: Qt.AlignHCenter
        visible: !root.summary
        // The logo comes from the manager's site, so it is only asked for when shown.
        imageSource: root.visible ? root.importer?.iconSource || "" : ""
        fallbackIcon: "document-import"
        iconSize: Kirigami.Units.iconSizes.huge
    }
    Kirigami.Heading {
        Layout.fillWidth: true
        level: 1
        text: root.summary ? KI18n.i18ncp("@title", "We found %1 item", "We found %1 items", root.summary.items) : KI18n.i18nc("@title %1 is a password manager", "Bring your passwords from %1", root.importer?.name || "")
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
    Controls.Label {
        Layout.fillWidth: true
        text: root.summary ? KI18n.i18n("They will be added when your vault is ready.") : root.guide ? KI18n.i18nc("%1 is a password manager, %2 a file format; a path through its menus follows", "In %1, export in %2 format from:", root.importer.name, root.guide.format) : ""
        textFormat: Text.PlainText
        color: Kirigami.Theme.disabledTextColor
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        visible: !root.summary && !!root.guide
        spacing: Kirigami.Units.smallSpacing
        Repeater {
            model: root.guide?.menuPath || []
            delegate: RowLayout {
                id: menuStep
                required property string modelData
                required property int index
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    visible: menuStep.index > 0
                    source: "go-next-symbolic"
                    color: Kirigami.Theme.disabledTextColor
                    isMask: true
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                    Accessible.ignored: true
                }
                Controls.Label {
                    text: menuStep.modelData
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                }
            }
        }
    }
    Controls.Label {
        Layout.fillWidth: true
        visible: !root.summary && text.length > 0
        text: root.guide?.note || ""
        textFormat: Text.PlainText
        color: Kirigami.Theme.disabledTextColor
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
    }
    Kirigami.LinkButton {
        Layout.alignment: Qt.AlignHCenter
        visible: !root.summary && !!root.guide
        text: KI18n.i18nc("@action:button", "See every step")
        onClicked: root.handbookRequested(root.guide.handbookSection)
    }

    DropArea {
        id: drop
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.largeSpacing
        implicitHeight: (root.summary ? found.implicitHeight : emptyFile.implicitHeight) + root.cardPadding * 2
        enabled: !root.reading
        onEntered: function (drag) {
            drag.accepted = drag.hasUrls || drag.formats.includes("text/uri-list");
            if (drag.accepted)
                drag.acceptProposedAction();
        }
        onDropped: function (event) {
            const url = root.droppedFileUrl(event);
            if (!url)
                return;
            event.acceptProposedAction();
            root.chooseFile(url);
        }

        DropFrame {
            anchors.fill: parent
            visible: !root.summary
            active: drop.containsDrag
        }
        Rectangle {
            anchors.fill: parent
            visible: !!root.summary
            radius: Kirigami.Units.cornerRadius
            color: drop.containsDrag ? Qt.alpha(Kirigami.Theme.highlightColor, 0.1) : "transparent"
            border.width: 1
            border.color: drop.containsDrag ? Kirigami.Theme.highlightColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
        }

        ColumnLayout {
            id: emptyFile
            anchors.centerIn: parent
            width: parent.width - root.cardPadding * 2
            visible: !root.summary
            spacing: Kirigami.Units.smallSpacing
            Controls.BusyIndicator {
                Layout.alignment: Qt.AlignHCenter
                visible: root.reading
                running: visible
            }
            Controls.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: root.reading ? KI18n.i18nc("@info:progress", "Reading the file…") : KI18n.i18n("Drop the exported file here")
                wrapMode: Text.Wrap
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: !root.reading
                horizontalAlignment: Text.AlignHCenter
                text: KI18n.i18n("Supported files: %1", (root.importer?.formats || []).map(extension => "." + extension).join(", "))
                textFormat: Text.PlainText
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
            }
            Controls.Button {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Kirigami.Units.smallSpacing
                visible: !root.reading
                text: KI18n.i18nc("@action:button", "Browse…")
                icon.name: "document-open"
                onClicked: sourceDialog.open()
            }
        }

        ColumnLayout {
            id: found
            anchors.centerIn: parent
            width: parent.width - root.cardPadding * 2
            visible: !!root.summary
            spacing: Kirigami.Units.smallSpacing
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Controls.Label {
                    Layout.fillWidth: true
                    text: root.fileName(root.file)
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    elide: Text.ElideMiddle
                }
                Controls.Button {
                    text: KI18n.i18nc("@action:button", "Change…")
                    icon.name: "document-open"
                    onClicked: sourceDialog.open()
                }
            }
            Repeater {
                model: (root.summary?.types || []).filter(row => row.count > 0)
                delegate: RowLayout {
                    id: countRow
                    required property var modelData
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Icon {
                        source: (EntryTypes.find(countRow.modelData.kind) || {
                                icon: "view-list-details"
                            }).icon
                        implicitWidth: Kirigami.Units.iconSizes.smallMedium
                        implicitHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: countRow.modelData.label
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                    }
                    Controls.Label {
                        text: Number(countRow.modelData.count).toLocaleString(Qt.locale(), "f", 0)
                        color: Kirigami.Theme.disabledTextColor
                    }
                }
            }
            Controls.ToolButton {
                Layout.leftMargin: -leftPadding
                visible: root.conversions.length > 0
                text: KI18n.i18nc("@title:group", "Conversion details (%1)", root.conversions.length)
                icon.name: root.detailsExpanded ? "arrow-down" : "arrow-right"
                onClicked: root.detailsExpanded = !root.detailsExpanded
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: root.detailsExpanded && root.conversions.length > 0
                text: root.conversions.map(note => note.text).join("\n")
                textFormat: Text.PlainText
                color: Kirigami.Theme.disabledTextColor
                wrapMode: Text.Wrap
            }
        }
    }

    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: root.problem.length > 0
        type: Kirigami.MessageType.Error
        text: root.problem
    }
    Kirigami.InlineMessage {
        Layout.fillWidth: true
        visible: root.losses.length > 0
        type: Kirigami.MessageType.Warning
        text: root.losses.map(note => note.text).join("\n")
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing
        Controls.Button {
            id: backButton
            text: KI18n.i18nc("@action:button", "Back")
            icon.name: "go-previous"
            enabled: !root.reading
            onClicked: root.backRequested()
        }
        Item {
            Layout.fillWidth: true
        }
        Controls.Button {
            visible: !root.summary
            flat: true
            text: KI18n.i18nc("@action:button", "Import Later")
            enabled: !root.reading
            onClicked: root.laterRequested()
        }
        ContinueButton {
            Layout.preferredHeight: backButton.implicitHeight
            text: KI18n.i18nc("@action:button", "Continue")
            enabled: !!root.summary
            onClicked: root.accepted()
        }
    }

    Dialogs.FileDialog {
        id: sourceDialog
        title: KI18n.i18nc("@title:window", "Select %1 Export", root.importer?.name || "")
        fileMode: Dialogs.FileDialog.OpenFile
        currentFolder: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
        nameFilters: root.importer?.fileFilters || []
        onAccepted: root.chooseFile(selectedFile)
    }
}
