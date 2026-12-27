pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.components as Components
import org.kde.ki18n
import org.kryptopass.desktop
import org.kryptopass.desktop as Backend

// The password for a new account, or to replace one, that the browser extension writes
// (Vault.NewPassword). Accepting it is the permission to write it and to save it.
PagePanel {
    id: root

    required property Backend.ShellController shellController
    required property Backend.SecretStore store
    readonly property string site: request?.site ?? ""
    readonly property var accounts: request?.accounts ?? []
    // The page has an empty field for the user of the account.
    readonly property bool asksUser: !!request?.users
    readonly property bool isNew: request?.use === "create"
    property bool adjusting: false
    // The same rows as to sign in: who the new account is for, or whose password
    // changes. What is typed may be somebody new.
    readonly property bool picks: asksUser || (accounts.length > 0 && !request?.adjusting)
    readonly property var people: asksUser ? (request.user && !request.users.includes(request.user) ? [request.user] : []).concat(request.users).map(user => ({
                name: user,
                exact: true
            })) : accounts.map((account, position) => ({
                name: account.label,
                detail: account.detail,
                entry: account.entry,
                exact: true,
                position: position
            }))
    readonly property var matches: {
        const typed = search.text.trim();
        const found = people.filter(person => person.name.toLocaleLowerCase().includes(typed.toLocaleLowerCase()));
        if (!asksUser)
            return found.concat({
                name: KI18n.i18nc("@item:inlistbox the account is not in the vault", "Another account"),
                icon: "list-add",
                position: -1
            });
        return !typed || people.some(person => person.name === typed) ? found : found.concat({
            name: typed,
            detail: KI18n.i18nc("@info a user that no account has yet", "New")
        });
    }
    readonly property var chosen: picks ? matches[rowsOfPeople.currentIndex] ?? null : null
    readonly property var kinds: ["password", "passphrase"]
    property string kind: "password"
    // The person asked for this kind now: if the website does not take it, they are told
    // why. The one from last time only gives way.
    property bool insists: false
    property string profile: ""
    // Characters or words; 0 until the user chooses.
    property int size: 0
    property var without: []
    property bool followSite: true
    // The language was chosen for this website, whatever its rules seem to be.
    property bool ownLetters: false
    readonly property var profiles: JSON.parse(backend.profilesJson || "[]")
    // Those of this kind: they only differ in the language.
    readonly property var languages: profiles.filter(profile => profile.kind === kind)
    readonly property var analysis: JSON.parse(backend.analysisJson || "{}")
    readonly property var asks: analysis.asks ?? null
    readonly property bool weak: !!analysis.usable && (!!analysis.reduced || analysis.strength === "weak" || analysis.strength === "fair")
    readonly property var strengths: ({
            weak: [KI18n.i18nc("@info strength of a password", "Weak"), Kirigami.Theme.negativeTextColor],
            fair: [KI18n.i18nc("@info strength of a password", "Fair"), Kirigami.Theme.neutralTextColor],
            strong: [KI18n.i18nc("@info strength of a password", "Strong"), Kirigami.Theme.positiveTextColor],
            veryStrong: [KI18n.i18nc("@info strength of a password", "Very strong"), Kirigami.Theme.positiveTextColor]
        })
    readonly property var strength: strengths[analysis.strength] ?? null

    function refresh() {
        let next = null;
        try {
            next = JSON.parse(root.shellController.newPassword());
        } catch (error) {
            next = null;
        }
        if (next?.id === root.request?.id)
            return;
        backend.clear();
        if (next) {
            backend.prepare();
            const last = JSON.parse(backend.lastJson);
            const known = root.profiles.find(profile => profile.id === next.choices.profile) ?? {
                kind: last.kind,
                id: last.profiles[last.kind]
            };
            root.insists = false;
            root.become(known.kind, known.id);
            root.size = next.choices.size;
            root.without = next.choices.without;
            root.followSite = next.choices.followPage;
            root.ownLetters = next.choices.ownLetters;
            excludedField.text = next.choices.excluded;
            search.text = "";
            root.adjusting = next.adjusting;
        }
        root.show(next, false);
        root.generate();
    }
    /// Password or passphrase, in the language used last for it unless `id` says another.
    function become(next, id) {
        kind = kinds.includes(next) ? next : "password";
        profile = (kind === next && id) || JSON.parse(backend.lastJson).profiles[kind] || languages[0]?.id || "";
        kindSelector.selectedIndex = kinds.indexOf(kind);
        languageChoice.expanded = false;
    }
    function choose(next) {
        if (next === kind)
            return;
        insists = true;
        size = 0;
        ownLetters = false;
        become(next, "");
        generate();
    }
    function generate() {
        if (!request)
            return;
        backend.request(JSON.stringify({
            profile: profile,
            size: size,
            without: without,
            addresses: request.address ? [request.address] : [],
            followSite: followSite,
            ownLetters: ownLetters,
            excluded: excludedField.text,
            page: {
                site: site,
                rules: request.rules,
                excluded: request.excluded
            }
        }));
    }
    function toggle(name, on) {
        without = on ? without.filter(other => other !== name) : without.concat(name);
        generate();
    }
    function another() {
        backend.another();
        renewed.restart();
    }
    function use() {
        const id = request?.id;
        if (!id || !ready || !analysis.usable)
            return;
        const value = backend.secret;
        // Hiding forgets the question, and its accounts with it.
        const user = asksUser ? chosen?.name ?? "" : "";
        const account = asksUser ? -1 : chosen?.position ?? -1;
        backend.accept();
        const choices = JSON.stringify({
            profile: profile,
            size: size,
            without: without,
            excluded: excludedField.text,
            followPage: followSite,
            ownLetters: ownLetters
        });
        hideForGood();
        shellController.answerNewPassword(id, value, user, account, choices);
        backend.clear();
    }
    function cancel() {
        const id = request?.id;
        hideForGood();
        backend.clear();
        if (id)
            shellController.answerNewPassword(id, "", "", -1, "{}");
    }

    onAnalysisChanged: {
        if (request && kind === "passphrase" && !insists && analysis.usable === false) {
            size = 0;
            become("password", "");
            generate();
        }
    }

    title: KI18n.i18nc("@title:window", "New Password")
    layerScope: "kryptopass-new-password"
    // So that it does not change sides while filtering.
    fullHeight: contentHeight + (picks ? Math.max(0, Math.min(people.length, rowsOfPeople.maxRows) - rowsOfPeople.count) * rowsOfPeople.rowHeight : 0)
    leastHeight: contentHeight - (rowsOfPeople.visible ? rowsOfPeople.implicitHeight - rowsOfPeople.rowHeight : 0)
    onOpened: picks ? search.focusField() : secret.forceActiveFocus()
    onDismissed: cancel()

    Backend.GeneratorController {
        id: backend
    }
    Connections {
        target: root.shellController
        function onBusActionRequested(action) {
            if (action === "newPasswordChanged")
                root.refresh();
        }
    }
    // Anywhere but on a button, which then does its own.
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: root.ready && !anotherButton.activeFocus && !adjustButton.activeFocus
        onActivated: root.use()
    }
    Shortcut {
        sequences: ["Alt+A"]
        enabled: root.ready
        onActivated: root.adjusting = !root.adjusting
    }
    Shortcut {
        sequences: [StandardKey.Refresh]
        enabled: root.ready
        onActivated: root.another()
    }

    component Chip: Kirigami.Chip {
        id: chip
        required property string name
        readonly property string demand: root.followSite ? root.asks?.[name] ?? "" : ""
        Layout.fillWidth: true
        closable: false
        // What the website asks for stays on, and does not look like a choice.
        enabled: demand !== "refused"
        opacity: demand === "required" ? 0.55 : 1
        checkable: demand === ""
        icon.name: demand === "required" ? "object-locked" : ""
        Controls.ToolTip.visible: hovered && demand === "required"
        Controls.ToolTip.text: KI18n.i18nc("@info:tooltip", "Set by the detected rules")
        checked: demand === "required" || (demand !== "refused" && !root.without.includes(name))
        onToggled: {
            const on = checked;
            root.toggle(name, on);
            // Clicking it broke the binding.
            checked = Qt.binding(() => chip.demand === "required" || (chip.demand !== "refused" && !root.without.includes(chip.name)));
        }
    }

    mainItem: ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Kirigami.Theme.inherit: false
        Kirigami.Theme.colorSet: Kirigami.Theme.Window

        PickerHeader {
            id: search
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            site: root.site
            view: rowsOfPeople
            searches: root.picks
            note: root.isNew ? KI18n.i18nc("@info what the password is for", "New account") : KI18n.i18nc("@info what the password is for", "Change password")
            placeholderText: root.asksUser ? KI18n.i18nc("@label:textbox", "Email or username") : KI18n.i18nc("@label whose password changes", "Account")
            accessibleName: root.asksUser ? KI18n.i18nc("@label:textbox", "Email or username") : KI18n.i18nc("@label whose password changes", "Account")
            onAccepted: root.use()
        }
        AccountRows {
            id: rowsOfPeople
            store: root.store
            Layout.fillWidth: true
            // On a short screen it is what gives way: it scrolls.
            Layout.fillHeight: true
            Layout.minimumHeight: rowHeight
            Layout.maximumHeight: implicitHeight
            visible: root.picks && count > 0
            panel: root
            rows: root.matches
            maxRows: 5
            pointerPasses: true
            // Whoever was chosen or the page has already, or the likely one.
            onModelChanged: currentIndex = count > 0 ? Math.max(0, search.text ? 0 : root.matches.findIndex(person => root.request?.other ? person.position === -1 : person.name === root.request?.user)) : -1
            onChosen: index => {
                currentIndex = index;
                root.use();
            }
        }
        Kirigami.Separator {
            Layout.fillWidth: true
            visible: rowsOfPeople.visible
            opacity: 0.5
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.smallSpacing

            Controls.Label {
                Layout.fillWidth: true
                visible: !!root.request?.refused
                wrapMode: Text.Wrap
                color: Kirigami.Theme.neutralTextColor
                text: KI18n.i18nc("@info", "The website did not accept the password. Check what it asks for.")
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.largeSpacing
                SecretText {
                    id: secret
                    Layout.fillWidth: true
                    Layout.minimumHeight: Kirigami.Units.gridUnit * 2
                    visible: !!root.analysis.usable
                    focus: true
                    secret: backend.secret
                    wrapMode: root.kind === "passphrase" ? Text.Wrap : Text.WrapAnywhere
                    verticalAlignment: Text.AlignVCenter
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * (backend.secret.length <= 24 ? 1.5 : 1.2)

                    NumberAnimation on opacity {
                        id: renewed
                        running: false
                        from: 0.2
                        to: 1
                        duration: Kirigami.Units.longDuration
                    }
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: !root.analysis.usable
                    wrapMode: Text.Wrap
                    color: Kirigami.Theme.neutralTextColor
                    text: root.analysis.message ?? ""
                }
                Controls.ToolButton {
                    id: anotherButton
                    display: Controls.AbstractButton.IconOnly
                    text: KI18n.i18nc("@action:button another password", "Another")
                    icon.name: "view-refresh"
                    Controls.ToolTip.visible: hovered
                    Controls.ToolTip.text: KI18n.i18nc("@info:tooltip F5 is a key", "Another password (F5)")
                    enabled: root.ready && !!root.analysis.usable
                    onClicked: root.another()
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !!root.strength
                spacing: Kirigami.Units.largeSpacing
                Controls.Label {
                    text: root.strength?.[0] ?? ""
                    color: root.strength?.[1] ?? Kirigami.Theme.textColor
                }
                Controls.Label {
                    Layout.fillWidth: true
                    opacity: 0.7
                    text: root.kind === "passphrase" ? KI18n.i18ncp("@info length of a passphrase", "%1 word", "%1 words", root.analysis.size || 0) : KI18n.i18ncp("@info length of a password", "%1 character", "%1 characters", root.analysis.size || 0)
                }
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: root.weak
                wrapMode: Text.Wrap
                color: Kirigami.Theme.neutralTextColor
                text: root.analysis.message || KI18n.i18nc("@info", "This password is easier to guess than usual.")
            }
            Controls.Label {
                Layout.fillWidth: true
                visible: !root.picks && text.length > 0
                text: root.request?.user ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                opacity: 0.7
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                visible: root.adjusting
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Separator {
                    Layout.fillWidth: true
                    opacity: 0.5
                }
                Components.RadioSelector {
                    id: kindSelector
                    Layout.fillWidth: true
                    consistentWidth: true
                    actions: [
                        Kirigami.Action {
                            text: KI18n.i18nc("@option:radio", "Password")
                            onTriggered: root.choose("password")
                        },
                        Kirigami.Action {
                            text: KI18n.i18nc("@option:radio a password made of words", "Passphrase")
                            onTriggered: root.choose("passphrase")
                        }
                    ]
                }
                // Before the rest, since it is why some may be fixed.
                RowLayout {
                    Layout.fillWidth: true
                    visible: !!root.asks?.text
                    spacing: Kirigami.Units.largeSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        opacity: root.followSite ? 0.8 : 0.5
                        text: KI18n.i18nc("@info %1 is a list such as: 8 to 16 characters, digits", "Detected rules: %1", root.asks?.text ?? "")
                    }
                    Controls.Switch {
                        checked: root.followSite
                        Accessible.name: KI18n.i18nc("@option:check", "Follow the detected rules")
                        Controls.ToolTip.visible: hovered
                        Controls.ToolTip.text: Accessible.name
                        onToggled: {
                            root.followSite = checked;
                            root.generate();
                        }
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing
                    Controls.Label {
                        text: root.kind === "passphrase" ? KI18n.i18nc("@label:slider", "Words") : KI18n.i18nc("@label:slider", "Length")
                    }
                    Controls.Slider {
                        id: slider
                        Layout.fillWidth: true
                        // A few websites only accept less. Their limits count characters.
                        readonly property var limits: root.followSite && root.kind === "password" ? root.asks : null
                        readonly property var range: root.kind === "passphrase" ? [3, 10] : [Math.max(8, limits?.min ?? 0), Math.min(64, limits?.max ?? 64)]
                        from: Math.min(range[0], root.analysis.size || range[0])
                        to: Math.max(range[1], root.analysis.size || 0)
                        stepSize: 1
                        snapMode: Controls.Slider.SnapAlways
                        Kirigami.StyleHints.tickMarkStepSize: -1
                        Accessible.name: root.kind === "passphrase" ? KI18n.i18n("Number of words") : KI18n.i18n("Password length")
                        onMoved: {
                            const chosen = Math.round(value);
                            if (chosen === root.size)
                                return;
                            root.size = chosen;
                            root.generate();
                        }
                        function sync() {
                            if (root.analysis.size && !pressed)
                                value = root.analysis.size;
                        }
                        onPressedChanged: sync()
                        Connections {
                            target: root
                            function onAnalysisChanged() {
                                Qt.callLater(slider.sync);
                            }
                        }
                    }
                    Controls.Label {
                        Layout.preferredWidth: Math.ceil(sizeMetrics.advanceWidth)
                        horizontalAlignment: Text.AlignRight
                        text: root.analysis.size || ""
                        TextMetrics {
                            id: sizeMetrics
                            text: "00"
                        }
                    }
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: backend.overlong
                    wrapMode: Text.Wrap
                    font: Kirigami.Theme.smallFont
                    color: Kirigami.Theme.neutralTextColor
                    text: KI18n.i18nc("@info", "Some websites ignore the end of a password this long.")
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.kind === "password"
                    uniformCellSizes: true
                    spacing: Kirigami.Units.smallSpacing
                    Chip {
                        name: "uppercase"
                        text: KI18n.i18nc("@option:check", "Uppercase")
                    }
                    Chip {
                        name: "digits"
                        text: KI18n.i18nc("@option:check", "Digits")
                    }
                    Chip {
                        name: "symbols"
                        text: KI18n.i18nc("@option:check", "Symbols")
                    }
                }
                InlineChoice {
                    id: languageChoice
                    Layout.fillWidth: true
                    label: root.kind === "passphrase" ? KI18n.i18nc("@label:listbox of the words of a passphrase", "Language") : KI18n.i18nc("@label:listbox which alphabet a password uses", "Letters")
                    options: root.languages.map(profile => profile.label)
                    currentIndex: Math.max(0, root.languages.findIndex(profile => profile.id === (root.analysis.profile ?? root.profile)))
                    onChosen: index => {
                        root.ownLetters = root.kind === "password";
                        root.profile = root.languages[index].id;
                        root.generate();
                    }
                }
                Controls.Label {
                    Layout.fillWidth: true
                    visible: !!root.analysis.lettersInDoubt
                    wrapMode: Text.Wrap
                    font: Kirigami.Theme.smallFont
                    color: Kirigami.Theme.neutralTextColor
                    text: KI18n.i18nc("@info", "The website may not accept these letters.")
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.kind === "password"
                    spacing: Kirigami.Units.largeSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        text: KI18n.i18nc("@label:textbox characters the password must not have", "Do not use")
                    }
                    Controls.TextField {
                        id: excludedField
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 8
                        maximumLength: 64
                        placeholderText: KI18n.i18nc("@info:placeholder characters that are easy to confuse", "e.g. O0l1")
                        font.family: Kirigami.Theme.fixedWidthFont.family
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                        Accessible.name: KI18n.i18nc("@label:textbox characters the password must not have", "Do not use")
                        onTextEdited: root.generate()
                    }
                }
            }
        }
        Kirigami.Separator {
            Layout.fillWidth: true
            opacity: 0.5
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing
            Controls.ToolButton {
                id: adjustButton
                enabled: root.ready
                icon.name: "configure"
                down: pressed || root.adjusting
                text: KI18n.i18nc("@action:button choose length and characters", "Adjust")
                onClicked: root.adjusting = !root.adjusting
            }
            Controls.Label {
                text: "Alt+A"
                opacity: 0.5
            }
            Item {
                Layout.fillWidth: true
            }
            AccentButton {
                id: useButton
                enabled: root.ready && !!root.analysis.usable
                icon.name: "dialog-ok-apply"
                // What it writes in the page: with a user, that field too.
                text: root.weak ? KI18n.i18nc("@action:button a weaker password", "Fill Anyway") : root.asksUser && root.chosen ? KI18n.i18nc("@action:button the user and the password", "Fill Account") : KI18n.i18nc("@action:button", "Fill Password")
                onClicked: root.use()
            }
        }
    }
}
