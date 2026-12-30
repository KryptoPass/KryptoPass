pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop
import org.kryptopass.desktop as Backend

// Corrects a login from the browser, from the notification that says it was saved or that
// offers to save it.
PagePanel {
    id: root

    required property Backend.ShellController shellController
    readonly property bool saved: !!request?.saved
    property string password: ""
    readonly property bool complete: password.length > 0 && (saved || userField.text.trim().length > 0)

    function refresh() {
        let next = null;
        try {
            next = JSON.parse(root.shellController.loginEdit());
        } catch (error) {
            next = null;
        }
        if (next?.id === root.request?.id)
            return;
        root.password = next?.password ?? "";
        userField.text = next?.user ?? "";
        passwordField.secretVisible = false;
        // The panel only needs to know which one it is.
        if (next)
            delete next.password;
        root.show(next, false);
    }
    function finish(accepted) {
        const id = root.request?.id;
        if (!id)
            return;
        const user = userField.text;
        const password = accepted ? root.password : "";
        root.hideForGood();
        root.password = "";
        userField.text = "";
        root.shellController.answerLoginEdit(id, user, password);
    }
    function save() {
        if (ready && complete)
            finish(true);
    }

    title: KI18n.i18nc("@title:window", "Edit Login")
    layerScope: "kryptopass-saved-login"
    // The user may go and copy what is missing.
    closesOnLeave: false
    onOpened: {
        userField.forceActiveFocus();
        userField.selectAll();
    }
    onDismissed: finish(false)

    Connections {
        target: root.shellController
        function onBusActionRequested(action) {
            if (action === "loginEditChanged")
                root.refresh();
        }
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: root.ready && !cancelButton.activeFocus
        onActivated: root.save()
    }

    mainItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.Window

        PickerHeader {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            site: root.request?.site ?? ""
            searches: false
            note: root.saved ? KI18n.i18nc("@info the login is in the vault", "Saved") : KI18n.i18nc("@info the login is not in the vault", "Not saved yet")
        }
        Kirigami.Separator {
            Layout.fillWidth: true
            opacity: 0.5
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                Controls.Label {
                    text: KI18n.i18nc("@label:textbox", "Email or username")
                }
                Controls.TextField {
                    id: userField
                    Layout.fillWidth: true
                    maximumLength: 254
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                    Accessible.name: KI18n.i18nc("@label:textbox", "Email or username")
                }
            }
            SecretInput {
                id: passwordField
                Layout.fillWidth: true
                label: KI18n.i18nc("@label", "Password")
                value: root.password
                concealed: true
                onValueEdited: value => root.password = value
            }
            RowLayout {
                Layout.fillWidth: true
                Controls.Button {
                    id: cancelButton
                    text: KI18n.i18nc("@action:button", "Cancel")
                    onClicked: root.finish(false)
                }
                Item {
                    Layout.fillWidth: true
                }
                Controls.Button {
                    text: KI18n.i18nc("@action:button", "Save")
                    icon.name: "document-save"
                    enabled: root.ready && root.complete
                    onClicked: root.save()
                }
            }
        }
    }
}
