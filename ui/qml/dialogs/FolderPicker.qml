pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

Controls.Button {
    id: picker

    property var folderRows: []
    property string selectedId: ""
    property string emptyLabel: KI18n.i18nc("@label folder name", "No folder")
    property string accessibleLabel: KI18n.i18nc("@label", "Folder")

    readonly property bool menuOpen: folderMenu.opened
    readonly property var selectedFolder: (folderRows || []).find(folder => folder.id === selectedId) || null
    readonly property string selectedName: selectedId === "" ? emptyLabel : selectedFolder ? selectedFolder.name : KI18n.i18n("Folder unavailable")
    readonly property var options: [
        {
            id: "",
            name: emptyLabel,
            depth: 0
        }
    ].concat(folderRows || [])

    signal folderSelected(string folderId)

    // KDE's native button background can paint `text`; keep the label in contentItem only.
    text: ""
    leftPadding: Kirigami.Units.mediumSpacing
    rightPadding: Kirigami.Units.mediumSpacing
    topPadding: Kirigami.Units.smallSpacing
    bottomPadding: Kirigami.Units.smallSpacing
    Accessible.role: Accessible.Button
    Accessible.name: KI18n.i18nc("@label label and value", "%1: %2", accessibleLabel, selectedName)
    Accessible.description: KI18n.i18n("Opens the list of folders.")
    onClicked: folderMenu.open()

    contentItem: RowLayout {
        spacing: Kirigami.Units.mediumSpacing

        PickerIcon {
            folder: picker.selectedFolder
        }
        Controls.Label {
            Layout.fillWidth: true
            text: picker.selectedName
            textFormat: Text.PlainText
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        Kirigami.Icon {
            source: "arrow-down"
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: width
            color: Kirigami.Theme.textColor
        }
    }

    component PickerIcon: FolderIcon {
        property var folder: null
        iconName: folder?.icon || "folder"
        colorValue: folder?.color || "transparent"
        monochrome: true
        iconSize: Kirigami.Units.iconSizes.small
        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
    }

    Controls.Menu {
        id: folderMenu
        y: picker.height
        width: picker.width

        Instantiator {
            model: picker.options

            delegate: Controls.MenuItem {
                id: folderMenuItem
                required property var modelData
                text: ""
                checkable: true
                checked: modelData.id === picker.selectedId
                Accessible.name: modelData.name
                Accessible.description: checked ? KI18n.i18nc("@info folder", "Chosen") : KI18n.i18n("Choose folder")

                // The checkmark at the end replaces the checkbox of the style.
                indicator: Item {}
                leftPadding: Kirigami.Units.largeSpacing
                rightPadding: Kirigami.Units.largeSpacing
                background: Rectangle {
                    radius: Kirigami.Units.cornerRadius
                    color: folderMenuItem.checked ? Qt.alpha(Kirigami.Theme.highlightColor, folderMenuItem.highlighted ? 0.25 : 0.15) : folderMenuItem.highlighted ? Qt.alpha(Kirigami.Theme.textColor, 0.08) : "transparent"
                }
                contentItem: RowLayout {
                    spacing: Kirigami.Units.mediumSpacing

                    PickerIcon {
                        Layout.leftMargin: Math.min(12, folderMenuItem.modelData.depth || 0) * Kirigami.Units.largeSpacing * 2
                        folder: folderMenuItem.modelData
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        text: folderMenuItem.modelData.name
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        Accessible.ignored: true
                    }
                    Kirigami.Icon {
                        opacity: folderMenuItem.checked ? 1 : 0
                        source: "checkmark"
                        color: Kirigami.Theme.highlightColor
                        isMask: true
                        implicitWidth: Kirigami.Units.iconSizes.small
                        implicitHeight: Kirigami.Units.iconSizes.small
                    }
                }

                onTriggered: {
                    picker.folderSelected(modelData.id);
                    folderMenu.close();
                }
            }

            onObjectAdded: function (index, object) {
                folderMenu.insertItem(index, object);
            }
            onObjectRemoved: function (index, object) {
                folderMenu.removeItem(object);
            }
        }
    }
}
