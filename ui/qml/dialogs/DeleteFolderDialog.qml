pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

Controls.Dialog {
    id: deleteFolderDialog

    required property SecretStore storeAdapter
    property string folderId: ""
    property bool pending: false
    property string operationError: ""

    signal deleteRequested(string folderId, bool deleteContents)

    anchors.centerIn: parent
    width: Math.min(440, parent.width - Kirigami.Units.gridUnit * 4)
    modal: true
    closePolicy: Controls.Popup.NoAutoClose
    readonly property string folderName: storeAdapter.folders.find(folder => folder.id === folderId)?.name || ""
    title: KI18n.i18nc("@title:window", "Delete Folder?")

    function openFor(id) {
        if (pending || storeAdapter.controller.busy || !id || ["all", "favorites", "trash"].includes(id))
            return;
        folderId = id;
        operationError = "";
        deleteContentsCheck.checked = false;
        open();
    }

    function submit() {
        if (pending || storeAdapter.controller.busy || !folderId)
            return;
        pending = true;
        operationError = "";
        deleteRequested(folderId, deleteContentsCheck.checked);
    }

    function finishSuccess() {
        pending = false;
        folderId = "";
        close();
    }

    readonly property Connections controllerConnections: Connections {
        target: deleteFolderDialog.storeAdapter.controller
        function onOperationSucceeded() {
            if (deleteFolderDialog.pending)
                deleteFolderDialog.finishSuccess();
        }
        function onOperationFailed() {
            if (!deleteFolderDialog.pending || deleteFolderDialog.storeAdapter.controller.busy)
                return;
            deleteFolderDialog.pending = false;
            deleteFolderDialog.operationError = deleteFolderDialog.storeAdapter.controller.errorMessage || KI18n.i18n("The folder could not be deleted. Try again.");
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: !!deleteFolderDialog.operationError
            type: Kirigami.MessageType.Error
            text: deleteFolderDialog.operationError
        }
        Controls.Label {
            Layout.fillWidth: true
            text: deleteContentsCheck.checked ? KI18n.i18n("“%1” will be deleted with everything in it, also from the trash and from synced devices. You will not be able to recover it.", deleteFolderDialog.folderName) : KI18n.i18n("“%1” will be deleted. Its contents will move to the parent folder.", deleteFolderDialog.folderName)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
        Controls.CheckBox {
            id: deleteContentsCheck
            Layout.fillWidth: true
            text: KI18n.i18nc("@option:check", "Also delete its contents")
            enabled: !deleteFolderDialog.pending && !deleteFolderDialog.storeAdapter.controller.busy
        }
    }

    footer: RowLayout {
        Controls.BusyIndicator {
            visible: deleteFolderDialog.pending
            running: visible
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: width
        }
        Item {
            Layout.fillWidth: true
        }
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Cancel")
            enabled: !deleteFolderDialog.pending && !deleteFolderDialog.storeAdapter.controller.busy
            onClicked: deleteFolderDialog.close()
        }
        Controls.Button {
            text: deleteFolderDialog.pending ? KI18n.i18nc("@info:progress", "Deleting…") : deleteContentsCheck.checked ? KI18n.i18nc("@action:button", "Delete Permanently") : KI18n.i18nc("@action:inmenu", "Delete Folder")
            icon.name: "edit-delete"
            enabled: !deleteFolderDialog.pending && !deleteFolderDialog.storeAdapter.controller.busy && !!deleteFolderDialog.folderId
            onClicked: deleteFolderDialog.submit()
        }
    }
}
