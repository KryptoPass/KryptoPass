pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import QtQuick.Dialogs as Dialogs
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop

// First run of this installation: choose or create the vault key, then back it up.
Rectangle {
    id: root

    required property KeyStore keyStore
    property url logo: ""
    signal restoreRequested
    signal handbookRequested(string section)
    signal setupFinished(string vaultKey)
    /// Reads exported files; null hides the way in from another manager.
    property var importer: null
    readonly property var importers: JSON.parse(importer?.importersJson || "[]")
    /// The export to add once the vault is open; null when there is none.
    property var importRequest: null
    /// The devices window, where a phone is paired and offers its key.
    property var devicesHost: null
    /// The phone the vault comes from: Sync starts with it in the new vault.
    property string phoneId: ""
    readonly property bool receivingFromPhone: visible && step === 5
    readonly property var connectedPhone: devicesHost ? devicesHost.devices.find(device => device.connection === "connected") || null : null
    readonly property var phoneTransfer: devicesHost ? devicesHost.inboundTransfer : ({})
    onPhoneTransferChanged: {
        if (receivingFromPhone && phoneTransfer.phase === "complete" && phoneTransfer.visible)
            Qt.callLater(reviewPhoneKey);
    }

    property int step: 0
    property int previousStep: 0
    property string chosenKey: ""
    property bool creating: false
    property bool importing: false
    property string importedFingerprint: ""
    property string reviewSource: "import"
    property bool backedUp: false
    property string errorText: ""
    readonly property var ownKeys: keyStore.entries.filter(key => key.statusCode === "valid" && key.canEncrypt && key.hasSecret)
    property string pickedKeyId: ""
    readonly property var existingKey: ownKeys.find(key => key.id === pickedKeyId) || ownKeys[0] || null
    readonly property var importedKey: importedFingerprint ? (keyStore.entries.find(key => key.id.toUpperCase() === importedFingerprint.toUpperCase()) || null) : null
    readonly property bool busy: creating || importing || keyStore.controller.operationBusy

    function reviewPhoneKey() {
        if (!receivingFromPhone || phoneTransfer.phase !== "complete")
            return;
        phoneId = String(phoneTransfer.deviceId);
        importedFingerprint = String(phoneTransfer.fingerprint).replace(/\s/g, "");
        reviewSource = "phone";
        devicesHost.controller.dismissInboundKeyTransfer();
        devicesHost.close();
        keyStore.controller.refreshKeys();
        step = 2;
    }

    // Pages in the order a person meets them, to slide the right way.
    readonly property var pageOrder: [0, 4, 5, 6, 1, 2, 2, 3]
    onStepChanged: {
        errorText = "";
        stepShift.x = pageOrder[root.step] > pageOrder[root.previousStep] ? 16 : -16;
        root.previousStep = root.step;
        setupHost.opacity = 0;
        stepFade.restart();
    }

    color: Kirigami.Theme.backgroundColor
    Kirigami.Theme.colorSet: Kirigami.Theme.View
    Kirigami.Theme.inherit: false

    /// They skipped the import: going back returns to where the passwords are.
    property bool importingLater: false
    function importLater() {
        importPage.clear();
        importRequest = null;
        importingLater = true;
        step = 1;
    }
    function chooseImporter(importer) {
        if (importPage.importer?.id !== importer.id)
            importPage.clear();
        importPage.importer = importer;
        step = 7;
    }

    function createVaultKey() {
        if (busy)
            return;
        errorText = "";
        creating = true;
        keyStore.controller.runOperation(JSON.stringify({
            action: "create",
            userid: Application.displayName,
            expiresDays: 0
        }));
    }

    function useExistingKey() {
        const key = existingKey;
        if (!key)
            return;
        if (key.needsOwnTrust) {
            importedFingerprint = key.id;
            reviewSource = "existing";
            backedUp = (key.health?.items || []).some(item => item.code === "backupSaved");
            step = 2;
            return;
        }
        setupFinished(key.id);
    }

    function importKey(url) {
        if (busy)
            return;
        errorText = "";
        importing = true;
        keyStore.controller.clearOperationError();
        keyStore.controller.runOperation(JSON.stringify({
            action: "import",
            path: url.toString()
        }));
    }

    Connections {
        target: root.keyStore.controller
        function onOperationFinished(fingerprint, message) {
            if (root.importing) {
                root.importing = false;
                root.importedFingerprint = fingerprint || "";
                if (root.importedFingerprint) {
                    // The key came from a local file, which is the backup the user already has.
                    root.reviewSource = "import";
                    root.backedUp = true;
                    Qt.callLater(function () {
                        const key = root.ownKeys.find(key => key.id.toUpperCase() === root.importedFingerprint.toUpperCase());
                        if (key) {
                            existingChoice.checked = true;
                            root.pickedKeyId = key.id;
                        }
                    });
                    root.step = 2;
                } else {
                    root.errorText = KI18n.i18n("The import returned no key.");
                }
                return;
            }
            if (!root.creating)
                return;
            root.creating = false;
            root.chosenKey = fingerprint;
            root.step = 3;
        }
        function onOperationFailed(message) {
            if (root.importing) {
                root.importing = false;
                root.keyStore.controller.clearOperationError();
                if (!message.toLowerCase().includes("cancel"))
                    root.errorText = message;
                return;
            }
            if (!root.creating)
                return;
            root.creating = false;
            // The error belongs to this screen; keep it out of the Keys view.
            root.keyStore.controller.clearOperationError();
            if (!message.toLowerCase().includes("cancel"))
                root.errorText = message;
        }
    }

    // Swallows pointer input so nothing behind the cover reacts.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Item {
        id: setupHost
        anchors.centerIn: parent
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 4, Kirigami.Units.gridUnit * 29)
        readonly property var currentPage: setupPages.children[root.step] || null
        height: Math.min(parent.height - Kirigami.Units.gridUnit * 2, currentPage && currentPage.implicitHeight > 0 ? currentPage.implicitHeight : setupPages.implicitHeight)
        opacity: 0
        transform: Translate {
            id: stepShift
            x: 0
        }
        Component.onCompleted: stepFade.start()

        StackLayout {
            id: setupPages
            anchors.fill: parent
            currentIndex: root.step

            // 0 — welcome
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    source: root.logo.toString() || "security-high"
                    fallback: "security-high"
                    implicitWidth: Kirigami.Units.iconSizes.enormous
                    implicitHeight: Kirigami.Units.iconSizes.enormous
                }
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 1
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.7
                    text: KI18n.i18nc("@title", "Welcome to %1", Application.displayName)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: KI18n.i18n("All your data safe, encrypted with OpenPGP and synced between your devices, with no accounts and no cloud.")
                    color: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.disabledTextColor, Kirigami.Theme.textColor, 0.4)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                AccentButton {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 14
                    Layout.preferredHeight: havePasswords.implicitHeight
                    text: KI18n.i18nc("@action:button", "Start from Scratch")
                    icon.name: "document-new"
                    onClicked: {
                        root.importRequest = null;
                        root.importingLater = false;
                        root.phoneId = "";
                        root.step = 1;
                    }
                }
                Controls.Button {
                    id: havePasswords
                    Layout.alignment: Qt.AlignHCenter
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 14
                    flat: true
                    text: KI18n.i18nc("@action:button", "I Already Have My Passwords…")
                    icon.name: "document-import"
                    onClicked: root.step = 4
                }
            }

            // 1 — vault key: two clear alternatives, the dedicated key first.
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    source: "view-certificate"
                    implicitWidth: Kirigami.Units.iconSizes.huge
                    implicitHeight: Kirigami.Units.iconSizes.huge
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    // As wide as the help button, so the title stays in the middle.
                    Item {
                        implicitWidth: vaultKeyHelp.width
                    }
                    Kirigami.Heading {
                        level: 1
                        text: root.importRequest ? KI18n.i18nc("@title", "Protect your passwords") : KI18n.i18nc("@title", "Vault key")
                    }
                    HelpButton {
                        id: vaultKeyHelp
                        help: KI18n.i18n("Everything you save is encrypted with this key. Only someone who holds its private part and knows its passphrase can open the vault.")
                    }
                }
                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: root.errorText.length > 0
                    type: Kirigami.MessageType.Error
                    text: root.errorText
                }

                Controls.Label {
                    Layout.fillWidth: true
                    visible: !!root.importRequest
                    text: KI18n.i18np("Your %1 item will be encrypted with this key.", "Your %1 items will be encrypted with this key.", root.importRequest?.items || 0)
                    color: Kirigami.Theme.disabledTextColor
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                Controls.ButtonGroup {
                    id: keyChoice
                }
                Controls.ItemDelegate {
                    id: createChoice
                    // The style sets every side by itself, so `padding` alone does nothing.
                    topPadding: originPage.cardPadding
                    bottomPadding: originPage.cardPadding
                    leftPadding: originPage.cardPadding
                    rightPadding: originPage.cardPadding
                    topInset: 0
                    bottomInset: 0
                    leftInset: 0
                    rightInset: 0
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    checkable: true
                    checked: true
                    enabled: !root.busy
                    Controls.ButtonGroup.group: keyChoice
                    Accessible.name: KI18n.i18nc("@option:radio", "Create a key for %1", Application.displayName)
                    background: Rectangle {
                        radius: Kirigami.Units.cornerRadius
                        color: createChoice.checked ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.10) : createChoice.hovered ? Kirigami.Theme.alternateBackgroundColor : "transparent"
                        border.width: createChoice.checked ? 2 : 1
                        border.color: createChoice.checked ? Kirigami.Theme.highlightColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
                    }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Controls.RadioButton {
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                            checked: createChoice.checked
                            focusPolicy: Qt.NoFocus
                            onClicked: createChoice.checked = true
                        }
                        Kirigami.Icon {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: originPage.cardIconOffset
                            source: "view-certificate-add"
                            selected: createChoice.highlighted
                            roundToIconSize: false
                            implicitWidth: originPage.cardIconSize
                            implicitHeight: originPage.cardIconSize
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            RowLayout {
                                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                                // A custom contentItem does not inherit the highlighted text color.
                                Controls.Label {
                                    text: KI18n.i18nc("@option:radio", "Create a key for %1", Application.displayName)
                                    font.weight: Font.DemiBold
                                    color: createChoice.highlighted ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                                }
                                FieldBadge {
                                    text: KI18n.i18nc("@label key option", "Recommended")
                                    ink: Kirigami.Theme.positiveTextColor
                                    fillOpacity: 0.12
                                }
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                text: KI18n.i18n("Only for your passwords. It locks and unlocks independently of the rest of your system.")
                                wrapMode: Text.Wrap
                                color: createChoice.highlighted ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.disabledTextColor
                                opacity: createChoice.highlighted ? 0.85 : 1
                            }
                        }
                    }
                }
                Controls.ItemDelegate {
                    id: existingChoice
                    // The style sets every side by itself, so `padding` alone does nothing.
                    topPadding: originPage.cardPadding
                    bottomPadding: originPage.cardPadding
                    leftPadding: originPage.cardPadding
                    rightPadding: originPage.cardPadding
                    topInset: 0
                    bottomInset: 0
                    leftInset: 0
                    rightInset: 0
                    Layout.fillWidth: true
                    checkable: true
                    enabled: !root.busy
                    Controls.ButtonGroup.group: keyChoice
                    Accessible.name: KI18n.i18nc("@option:radio", "Use one of my keys")
                    background: Rectangle {
                        radius: Kirigami.Units.cornerRadius
                        color: existingChoice.checked ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g, Kirigami.Theme.highlightColor.b, 0.10) : existingChoice.hovered ? Kirigami.Theme.alternateBackgroundColor : "transparent"
                        border.width: existingChoice.checked ? 2 : 1
                        border.color: existingChoice.checked ? Kirigami.Theme.highlightColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
                    }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Controls.RadioButton {
                            Layout.alignment: Qt.AlignTop
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                            checked: existingChoice.checked
                            focusPolicy: Qt.NoFocus
                            onClicked: existingChoice.checked = true
                        }
                        Kirigami.Icon {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: originPage.cardIconOffset
                            source: "view-certificate"
                            selected: existingChoice.highlighted
                            roundToIconSize: false
                            implicitWidth: originPage.cardIconSize
                            implicitHeight: originPage.cardIconSize
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Kirigami.Units.smallSpacing
                            Controls.Label {
                                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                                verticalAlignment: Text.AlignVCenter
                                text: KI18n.i18nc("@option:radio", "Use one of my keys")
                                font.weight: Font.DemiBold
                                color: existingChoice.highlighted ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                            }
                            Controls.Label {
                                Layout.fillWidth: true
                                visible: !existingChoice.checked || root.ownKeys.length === 0
                                text: existingChoice.checked ? KI18n.i18n("There are no private keys on this computer.") : KI18n.i18n("Use an OpenPGP key you already have, or import one.")
                                wrapMode: Text.Wrap
                                color: existingChoice.highlighted ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.disabledTextColor
                                opacity: existingChoice.highlighted ? 0.85 : 1
                            }
                            KeyChoiceList {
                                Layout.fillWidth: true
                                visible: existingChoice.checked && root.ownKeys.length > 0
                                enabled: !root.busy
                                keys: root.ownKeys
                                wording: root.keyStore.wording
                                selectedId: root.existingKey?.id || ""
                                onPicked: id => root.pickedKeyId = id
                            }
                            Controls.Button {
                                Layout.alignment: Qt.AlignLeft
                                visible: existingChoice.checked
                                text: KI18n.i18nc("@action:button", "Import Private Key…")
                                icon.name: "document-import"
                                enabled: !root.busy
                                onClicked: importDialog.open()
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Controls.Button {
                        id: vaultKeyBack
                        text: KI18n.i18nc("@action:button", "Back")
                        icon.name: "go-previous"
                        enabled: !root.busy
                        onClicked: root.step = root.importRequest ? 7 : root.importingLater ? 6 : 0
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    ContinueButton {
                        Layout.preferredHeight: vaultKeyBack.implicitHeight
                        text: root.creating ? KI18n.i18nc("@info:progress", "Creating the key…") : KI18n.i18nc("@action:button", "Continue")
                        enabled: !root.busy && (createChoice.checked || (existingChoice.checked && !!root.existingKey))
                        onClicked: {
                            if (createChoice.checked)
                                root.createVaultKey();
                            else
                                root.useExistingKey();
                        }
                    }
                }
            }

            // 2 — review an imported or selected key before it becomes the vault key.
            KeyReviewPage {
                title: root.reviewSource === "import" ? KI18n.i18nc("@title", "Review the imported key") : KI18n.i18nc("@title", "Review the selected key")
                subtitle: KI18n.i18n("Verify your key's fingerprint and mark it as your own to use it in your vault.")
                selectedKey: root.importedKey
                keyStore: root.keyStore
                importedFromFile: root.reviewSource === "import"
                onBackRequested: root.step = root.reviewSource === "phone" ? 5 : 1
                onAccepted: {
                    root.chosenKey = root.importedFingerprint;
                    // The phone holds the other copy of its key.
                    if (root.reviewSource === "phone")
                        root.setupFinished(root.chosenKey);
                    else
                        root.step = 3;
                }
            }

            // 3 — back up the new key
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    source: root.backedUp ? "dialog-ok-apply" : "document-save"
                    implicitWidth: Kirigami.Units.iconSizes.huge
                    implicitHeight: Kirigami.Units.iconSizes.huge
                }
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 1
                    text: root.backedUp ? KI18n.i18nc("@title", "Backup saved") : KI18n.i18nc("@title", "Save a backup of your key")
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !root.backedUp
                    Controls.Label {
                        text: KI18n.i18n("Without it you will not be able to open the vault if you lose this computer.")
                        color: Kirigami.Theme.disabledTextColor
                        wrapMode: Text.Wrap
                    }
                }
                AccentButton {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Layout.preferredHeight: vaultKeyBack.implicitHeight
                    visible: !root.backedUp
                    text: KI18n.i18nc("@action:button", "Save Key Backup…")
                    icon.name: "document-save-as"
                    enabled: !root.busy
                    onClicked: keyOperation.openFor("backupPrivate", root.chosenKey)
                }
                Controls.Button {
                    visible: !root.backedUp
                    Layout.alignment: Qt.AlignHCenter
                    text: KI18n.i18nc("@action:button", "Later")
                    flat: true
                    enabled: !root.busy
                    onClicked: root.setupFinished(root.chosenKey)
                }
                ContinueButton {
                    visible: root.backedUp
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    text: KI18n.i18nc("@action:button", "Open Vault")
                    enabled: !root.busy
                    onClicked: root.setupFinished(root.chosenKey)
                }
            }

            // 4 — where the passwords are now
            ColumnLayout {
                id: originPage
                spacing: Kirigami.Units.largeSpacing
                readonly property real choiceWidth: Kirigami.Units.gridUnit * 18
                readonly property real cardPadding: Kirigami.Units.largeSpacing * 2
                // The drawing fills under three quarters of its box: this size makes it match the radio button.
                readonly property real cardIconSize: Math.round(Kirigami.Units.iconSizes.smallMedium * 1.3)
                // Keeps the bigger box centered on the title line.
                readonly property real cardIconOffset: Math.round((Kirigami.Units.iconSizes.smallMedium - cardIconSize) / 2)
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 1
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.7
                    text: KI18n.i18nc("@title", "Where are your passwords?")
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                Controls.Label {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Kirigami.Units.largeSpacing
                    text: KI18n.i18n("Choose how to bring your vault to this computer.")
                    color: Kirigami.Theme.disabledTextColor
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                Controls.Button {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.minimumWidth: originPage.choiceWidth
                    text: KI18n.i18nc("@action:button where the passwords are", "In KryptoPass on My Phone")
                    // Two computers cannot be paired yet; a backup carries the vault between them.
                    icon.name: "smartphone"
                    onClicked: {
                        root.importRequest = null;
                        root.step = 5;
                    }
                }
                Controls.Button {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.minimumWidth: originPage.choiceWidth
                    text: KI18n.i18nc("@action:button where the passwords are", "In Another Password Manager")
                    visible: root.importers.length > 0
                    icon.name: "document-import"
                    onClicked: {
                        root.importRequest = null;
                        root.phoneId = "";
                        importPage.clear();
                        root.step = 6;
                    }
                }
                Controls.Button {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.minimumWidth: originPage.choiceWidth
                    text: KI18n.i18nc("@action:button where the passwords are", "In a Backup")
                    icon.name: "view-history"
                    onClicked: root.restoreRequested()
                }
                Controls.Button {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    flat: true
                    text: KI18n.i18nc("@action:button", "Back")
                    icon.name: "go-previous"
                    onClicked: root.step = 0
                }
            }

            // 5 — pair the phone, then receive its key
            ColumnLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    // Without "-symbolic", this size is a color drawing.
                    source: "smartphone-symbolic"
                    fallback: "smartphone"
                    isMask: true
                    color: Kirigami.Theme.textColor
                    implicitWidth: Kirigami.Units.iconSizes.huge
                    implicitHeight: Kirigami.Units.iconSizes.huge
                }
                Kirigami.Heading {
                    Layout.fillWidth: true
                    level: 1
                    text: root.connectedPhone ? KI18n.i18nc("@title", "Send your key from the phone") : KI18n.i18nc("@title", "Pair your phone")
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: root.connectedPhone ? KI18n.i18n("On %1, open your key in Keys and tap “Send to Desktop”.", root.devicesHost.deviceName(root.connectedPhone)) : KI18n.i18n("Connect it to sync your vault and authorize this computer.")
                    textFormat: Text.PlainText
                    color: Kirigami.Theme.disabledTextColor
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                Controls.BusyIndicator {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !!root.connectedPhone
                    running: visible
                    Accessible.name: KI18n.i18nc("@info:progress", "Waiting for the key…")
                }
                AccentButton {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 14
                    Layout.preferredHeight: vaultKeyBack.implicitHeight
                    visible: !root.connectedPhone
                    text: KI18n.i18nc("@action:button", "Pair…")
                    icon.name: "smartphone"
                    onClicked: root.devicesHost.open()
                }
                Controls.Button {
                    Layout.alignment: Qt.AlignHCenter
                    flat: true
                    text: KI18n.i18nc("@action:button", "Back")
                    icon.name: "go-previous"
                    onClicked: root.step = 4
                }
            }

            // 6 — which manager the passwords come from: whatever the catalog has.
            ColumnLayout {
                id: managerPage
                spacing: Kirigami.Units.largeSpacing
                readonly property int columns: Math.max(1, Math.min(4, root.importers.length))
                readonly property real tileWidth: Kirigami.Units.gridUnit * 6.5
                readonly property real tileHeight: Kirigami.Units.gridUnit * 6
                readonly property int rows: Math.ceil(root.importers.length / columns)
                Kirigami.Heading {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Kirigami.Units.largeSpacing
                    level: 1
                    text: KI18n.i18nc("@title", "Which password manager do you use?")
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
                GridView {
                    id: managers
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: cellWidth * managerPage.columns
                    // With many rows, the one cut in half shows that there are more.
                    implicitHeight: cellHeight * (managerPage.rows > 3 ? 3.5 : managerPage.rows)
                    cellWidth: managerPage.tileWidth + Kirigami.Units.largeSpacing
                    cellHeight: managerPage.tileHeight + Kirigami.Units.largeSpacing
                    clip: managerPage.rows > 3
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.importers
                    Controls.ScrollBar.vertical: Controls.ScrollBar {}
                    delegate: Item {
                        id: managerCell
                        required property var modelData
                        width: managers.cellWidth
                        height: managers.cellHeight
                        Controls.AbstractButton {
                            id: managerTile
                            anchors.centerIn: parent
                            width: managerPage.tileWidth
                            height: managerPage.tileHeight
                            padding: Kirigami.Units.largeSpacing
                            hoverEnabled: true
                            text: managerCell.modelData.name
                            Accessible.name: text
                            Keys.onReturnPressed: clicked()
                            Keys.onEnterPressed: clicked()
                            onClicked: root.chooseImporter(managerCell.modelData)
                            background: Rectangle {
                                radius: Kirigami.Units.cornerRadius
                                color: managerTile.down ? Qt.alpha(Kirigami.Theme.highlightColor, 0.15) : managerTile.hovered ? Kirigami.Theme.alternateBackgroundColor : "transparent"
                                border.width: managerTile.visualFocus ? 2 : 1
                                border.color: managerTile.hovered || managerTile.visualFocus ? Kirigami.Theme.highlightColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)
                            }
                            contentItem: ColumnLayout {
                                spacing: Kirigami.Units.smallSpacing
                                Item {
                                    Layout.fillHeight: true
                                }
                                Kirigami.Icon {
                                    Layout.alignment: Qt.AlignHCenter
                                    // Asks the manager's site for its logo, so only once this page is open.
                                    source: managerPage.visible && managerCell.modelData.iconSource || "document-import"
                                    fallback: "document-import"
                                    placeholder: "document-import"
                                    implicitWidth: Kirigami.Units.iconSizes.large
                                    implicitHeight: Kirigami.Units.iconSizes.large
                                }
                                Controls.Label {
                                    Layout.fillWidth: true
                                    text: managerTile.text
                                    textFormat: Text.PlainText
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                }
                                Item {
                                    Layout.fillHeight: true
                                }
                            }
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Controls.Button {
                        text: KI18n.i18nc("@action:button", "Back")
                        icon.name: "go-previous"
                        onClicked: root.step = 4
                    }
                    Item {
                        Layout.fillWidth: true
                    }
                    Controls.Button {
                        flat: true
                        text: KI18n.i18nc("@action:button", "Import Later")
                        onClicked: root.importLater()
                    }
                }
            }

            // 7 — the exported file and what it has
            SetupImportPage {
                id: importPage
                controller: root.importer
                onBackRequested: root.step = 6
                onLaterRequested: root.importLater()
                onHandbookRequested: section => root.handbookRequested(section)
                onAccepted: {
                    root.importRequest = {
                        url: file,
                        importerId: importer.id,
                        summaryJson: summaryJson,
                        items: summary.items
                    };
                    root.step = 1;
                }
            }
        }
    }

    ParallelAnimation {
        id: stepFade
        NumberAnimation {
            target: setupHost
            property: "opacity"
            to: 1
            duration: 150
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: stepShift
            property: "x"
            to: 0
            duration: 150
            easing.type: Easing.OutCubic
        }
    }

    // One discreet way into the handbook instead of a "?" on every line.
    Controls.ToolButton {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.largeSpacing * 2
        text: KI18n.i18nc("@action:button", "Need help?")
        icon.name: "help-contents"
        onClicked: root.handbookRequested("first-run")
    }

    Dialogs.FileDialog {
        id: importDialog
        title: KI18n.i18nc("@title:window", "Select OpenPGP Key to Import")
        fileMode: Dialogs.FileDialog.OpenFile
        nameFilters: [KI18n.i18n("OpenPGP files (*.asc *.gpg *.pgp *.key)"), KI18n.i18n("All files (*)")]
        onAccepted: root.importKey(selectedFile)
    }

    KeyOperationDialog {
        id: keyOperation
        keyStore: root.keyStore
        onClosed: {
            if (action === "backupPrivate" && completionMessage) {
                root.backedUp = true;
                return;
            }
        }
    }
}
