pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop as Backend

// Which account the browser extension fills (Vault.Fill).
PagePanel {
    id: root

    required property Backend.ShellController shellController
    required property Backend.SecretStore store
    readonly property var accounts: request?.accounts ?? []
    // Generated for this site, without knowing whether it took them.
    readonly property var kept: request?.kept ?? []
    // Looking in the whole vault instead of in this site's accounts.
    property bool everywhere: false
    property var found: []
    // The only account, of another site, when all there is to do is to confirm it.
    readonly property var confirming: request?.confirm ? accounts[0] : null
    readonly property string site: request?.site ?? ""
    readonly property var matches: {
        if (confirming)
            return [];
        if (everywhere)
            return found;
        const words = search.text.toLocaleLowerCase().split(/\s+/).filter(word => word);
        return accounts.concat(kept).filter(account => {
            const text = [account.name, account.address, account.detail, account.title].join(" ").toLocaleLowerCase();
            return words.every(word => text.includes(word));
        });
    }
    function refresh() {
        let next = null;
        try {
            next = JSON.parse(root.shellController.fillChoice());
        } catch (error) {
            next = null;
        }
        if (next?.id === root.request?.id)
            return;
        // Confirming goes on in the same window.
        const stays = !!next?.confirm && root.focused;
        root.show(next, stays);
        root.setEverywhere(false);
        search.text = "";
    }
    function setEverywhere(on) {
        root.everywhere = on;
        root.found = [];
        if (on)
            searchTimer.restart();
        root.selectFirst();
    }
    // KryptoPass says whether the first account is likely. While filtering, one of
    // another address is never chosen for the user.
    function selectFirst() {
        // Whatever is found in the whole vault asks to confirm afterwards.
        const likely = everywhere ? root.found.length > 0 : search.text.length > 0 ? root.matches[0]?.exact : root.request?.firstIsLikely;
        list.currentIndex = likely ? 0 : -1;
        list.positionViewAtBeginning();
    }
    function answer(position) {
        const id = root.request?.id;
        if (!id)
            return;
        root.hideForGood();
        search.text = "";
        root.shellController.answerFillChoice(id, position);
    }
    function choose(index) {
        const account = root.matches[index];
        if (!root.ready)
            return;
        if (confirming)
            root.answer(0);
        else if (account && everywhere)
            root.shellController.answerFillOther(root.request.id, account.id);
        else if (account?.kept) {
            const id = root.request.id;
            root.hideForGood();
            root.shellController.answerFillKept(id, account.kept);
        } else if (account)
            root.answer(account.position);
        else if (accounts.length + kept.length === 0 && !everywhere)
            root.setEverywhere(true);
    }

    title: KI18n.i18nc("@title:window", "Choose Account")
    keyboardHere: active && search.searching
    layerScope: "kryptopass-account-picker"
    fullHeight: search.implicitHeight + Math.min(list.maxRows, everywhere ? list.maxRows : Math.max(accounts.length + kept.length, 1)) * list.rowHeight + Kirigami.Units.gridUnit * 3
    // The field's width, and a little more if an account does not fit in it.
    contentWidth: {
        const widest = Math.max(0, ...accounts.concat(kept).map(account => metrics.advanceWidth(account.name) + metrics.advanceWidth(list.detailOf(account))));
        return Math.min(widest + Kirigami.Units.iconSizes.medium + Kirigami.Units.gridUnit * 4, fieldWidth + Kirigami.Units.gridUnit * 5);
    }
    onOpened: {
        root.selectFirst();
        search.focusField();
    }
    onDismissed: root.answer(-1)

    FontMetrics {
        id: metrics
        font: Kirigami.Theme.defaultFont
    }
    Connections {
        target: root.shellController
        function onBusActionRequested(action) {
            if (action === "fillChoiceChanged")
                root.refresh();
        }
    }
    Timer {
        id: searchTimer
        interval: 60
        onTriggered: root.found = root.everywhere ? JSON.parse(root.shellController.searchFillAccounts(search.text)) : []
    }
    Shortcut {
        sequences: ["Alt+F"]
        enabled: root.ready && !root.confirming
        onActivated: root.setEverywhere(!root.everywhere)
    }

    mainItem: ColumnLayout {
        id: content
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.Window

        PickerHeader {
            id: search
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            site: root.site
            view: list
            readOnly: !!root.confirming
            placeholderText: root.everywhere ? KI18n.i18nc("@info:placeholder", "Search the whole vault") : root.confirming ? root.site : KI18n.i18nc("@info:placeholder", "Search account")
            accessibleName: root.everywhere ? placeholderText : KI18n.i18nc("@label:textbox %1 is a web site", "Filter the accounts for %1", root.site)
            onTextChanged: {
                if (root.everywhere)
                    searchTimer.restart();
            }
            onAccepted: root.choose(list.currentIndex)
        }
        AccountRows {
            id: list
            store: root.store
            Layout.fillWidth: true
            Layout.fillHeight: true
            panel: root
            rows: root.matches
            // The view picks its first row by itself when the rows change.
            onModelChanged: root.selectFirst()
            onChosen: index => root.choose(index)
        }
        Controls.Label {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            visible: root.matches.length === 0 && !root.confirming && (search.text.length > 0 || !root.everywhere)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            opacity: 0.6
            text: root.accounts.length + root.kept.length === 0 && !root.everywhere ? KI18n.i18nc("@info %1 is a web site", "No accounts for %1", root.site) : KI18n.i18nc("@info", "No matches")
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            visible: !!root.confirming
            spacing: Kirigami.Units.largeSpacing

            Controls.Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.bold: true
                text: root.confirming?.name ?? ""
            }
            Controls.Label {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                text: root.confirming?.address ? KI18n.i18nc("@info %1 and %2 are web sites", "This account is from %1. Fill it in %2?", root.confirming.address, root.site) : KI18n.i18nc("@info %1 is a web site", "This account has no address. Fill it in %1?", root.site)
            }
            RowLayout {
                Layout.fillWidth: true

                Controls.Button {
                    focusPolicy: Qt.NoFocus
                    text: KI18n.i18nc("@action:button", "Cancel")
                    onClicked: root.answer(-1)
                }
                Item {
                    Layout.fillWidth: true
                }
                Controls.Button {
                    focusPolicy: Qt.NoFocus
                    enabled: root.ready
                    text: KI18n.i18nc("@action:button", "Fill")
                    onClicked: root.choose(0)
                }
            }
        }
        Kirigami.Separator {
            Layout.fillWidth: true
            visible: footer.visible
            opacity: 0.5
        }
        Controls.ItemDelegate {
            id: footer
            Layout.fillWidth: true
            visible: !root.confirming
            enabled: root.ready
            focusPolicy: Qt.NoFocus
            hoverEnabled: true
            leftPadding: Kirigami.Units.mediumSpacing
            rightPadding: Kirigami.Units.largeSpacing
            topPadding: Kirigami.Units.smallSpacing
            bottomPadding: Kirigami.Units.smallSpacing
            text: root.everywhere ? KI18n.i18nc("@action:button %1 is a web site", "Only Accounts for %1", root.site) : KI18n.i18nc("@action:button", "Search the Whole Vault")
            background: null
            onClicked: root.setEverywhere(!root.everywhere)

            contentItem: RowLayout {
                spacing: Kirigami.Units.largeSpacing
                opacity: footer.hovered ? 1 : 0.7

                Kirigami.Icon {
                    source: root.everywhere ? "view-filter" : "search"
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                }
                Controls.Label {
                    Layout.fillWidth: true
                    text: footer.text
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                }
                Controls.Label {
                    text: "Alt+F"
                    opacity: 0.7
                }
            }
        }
    }
}
