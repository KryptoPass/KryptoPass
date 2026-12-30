pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.kirigamiaddons.components as Components
import org.kde.ki18n
import org.kryptopass.desktop
import org.kryptopass.desktop as Backend

// Shows a password from the start; the choices below change it at once.
Controls.ApplicationWindow {
    id: generator
    objectName: "generatorWindow"

    readonly property bool opened: visible
    /// Of the item the password is for.
    property var addresses: []
    property string itemId: ""
    readonly property var kinds: ["password", "passphrase", "pin"]
    readonly property string kind: kinds[kindSelector.selectedIndex] || "password"
    /// Id of the profile chosen for each kind.
    property var chosen: ({})
    /// Characters or words; 0 until the user chooses.
    property int size: 0
    /// The language was chosen for this website, whatever its rules say.
    property bool ownLetters: false
    readonly property var profiles: JSON.parse(backend.profilesJson || "[]")
    /// The profiles of this kind: they only differ in the language.
    readonly property var languages: profiles.filter(profile => profile.kind === kind)
    readonly property var analysis: JSON.parse(backend.analysisJson || "{}")
    readonly property real margin: Kirigami.Units.largeSpacing * 2
    readonly property real cardPadding: Kirigami.Units.largeSpacing * 1.5
    readonly property color cardBorder: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.25)

    signal generated(string value)
    signal historyRequested

    flags: Qt.Dialog | Qt.WindowTitleHint | Qt.WindowSystemMenuHint | Qt.WindowCloseButtonHint
    modality: Qt.WindowModal
    width: Kirigami.Units.gridUnit * 27
    height: Kirigami.Units.gridUnit * 27
    minimumWidth: Kirigami.Units.gridUnit * 22
    minimumHeight: Kirigami.Units.gridUnit * 24
    title: KI18n.i18nc("@title:window", "Generate Password")

    function openGenerator(itemAddresses, item: string) {
        addresses = Array.from(itemAddresses || []);
        itemId = item;
        size = 0;
        ownLetters = false;
        for (const chip of [uppercaseChip, digitsChip, symbolsChip])
            chip.checked = true;
        followSiteSwitch.checked = true;
        backend.prepare();
        const last = JSON.parse(backend.lastJson);
        chosen = last.profiles;
        kindSelector.selectedIndex = Math.max(0, kinds.indexOf(last.kind));
        request();
        if (!visible) {
            x = screen.virtualX + Math.round((screen.width - width) / 2);
            y = screen.virtualY + Math.round((screen.height - height) / 2);
        }
        show();
        raise();
        requestActivate();
        useButton.forceActiveFocus();
    }
    function request() {
        const classes = {
            uppercase: uppercaseChip,
            digits: digitsChip,
            symbols: symbolsChip
        };
        backend.request(JSON.stringify({
            profile: chosen[kind] || profiles.find(profile => profile.kind === kind)?.id || "",
            size: size,
            without: kind === "password" ? Object.keys(classes).filter(name => !classes[name].checked) : [],
            addresses: addresses,
            followSite: followSiteSwitch.checked,
            ownLetters: ownLetters
        }));
    }
    function another() {
        backend.another();
        renewed.restart();
    }
    function use() {
        if (!analysis.usable)
            return;
        backend.accept();
        backend.remember(addresses, itemId);
        generated(backend.secret);
        close();
    }

    /// The profile and the website may set another size than the one asked for.
    function showSize() {
        if (analysis.size && !sizeSlider.pressed)
            sizeSlider.value = analysis.size;
    }
    /// The language in use, which the website may set too.
    function showLanguage() {
        const used = analysis.profile || chosen[kind];
        languageField.currentIndex = Math.max(0, languages.findIndex(profile => profile.id === used));
    }

    // Later, when the slider already has the range for it.
    onAnalysisChanged: {
        Qt.callLater(showSize);
        showLanguage();
    }
    onKindChanged: {
        size = 0;
        if (visible)
            request();
    }
    onVisibleChanged: {
        if (!visible) {
            addresses = [];
            backend.clear();
        }
    }

    Backend.GeneratorController {
        id: backend
    }
    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: !languageField.popup.visible
        onActivated: generator.close()
    }
    Shortcut {
        sequences: ["Return", "Enter"]
        enabled: !languageField.popup.visible && !cancelButton.activeFocus && !historyButton.activeFocus && !anotherButton.activeFocus
        onActivated: generator.use()
    }
    Shortcut {
        sequences: [StandardKey.Refresh]
        onActivated: generator.another()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: generator.margin
        spacing: Kirigami.Units.largeSpacing * 1.5

        Components.RadioSelector {
            id: kindSelector
            Layout.fillWidth: true
            consistentWidth: true
            actions: [
                Kirigami.Action {
                    text: KI18n.i18nc("@option:radio", "Password")
                },
                Kirigami.Action {
                    text: KI18n.i18nc("@option:radio a password made of words", "Passphrase")
                },
                Kirigami.Action {
                    text: KI18n.i18nc("@option:radio", "PIN")
                }
            ]
        }

        // The password. It takes what the choices leave free.
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: Kirigami.Units.gridUnit * 7
            Kirigami.Theme.inherit: false
            Kirigami.Theme.colorSet: Kirigami.Theme.View
            radius: Kirigami.Units.cornerRadius
            color: Kirigami.Theme.backgroundColor
            border.width: 1
            border.color: generator.cardBorder

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: generator.cardPadding
                spacing: Kirigami.Units.largeSpacing

                SecretText {
                    id: secretText
                    objectName: "generatedSecret"
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !!generator.analysis.usable
                    secret: backend.secret
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: generator.kind === "passphrase" ? Text.Wrap : Text.WrapAnywhere
                    // Long ones have to fit as well.
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * (secret.length <= 24 ? 2.4 : secret.length <= 48 ? 1.8 : 1.5)

                    NumberAnimation on opacity {
                        id: renewed
                        running: false
                        from: 0.2
                        to: 1
                        duration: Kirigami.Units.longDuration
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: !generator.analysis.usable && !!generator.analysis.message
                    spacing: Kirigami.Units.smallSpacing
                    Item {
                        Layout.fillHeight: true
                    }
                    Kirigami.Icon {
                        Layout.alignment: Qt.AlignHCenter
                        source: "dialog-warning"
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: Kirigami.Units.iconSizes.medium
                    }
                    Controls.Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: generator.analysis.message || ""
                    }
                    Item {
                        Layout.fillHeight: true
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.largeSpacing

                    ColumnLayout {
                        id: strength
                        readonly property var levels: ({
                                weak: [0.25, Kirigami.Theme.negativeTextColor, KI18n.i18nc("@info strength of a password", "Weak")],
                                fair: [0.5, Kirigami.Theme.neutralTextColor, KI18n.i18nc("@info strength of a password", "Fair")],
                                strong: [0.75, Kirigami.Theme.positiveTextColor, KI18n.i18nc("@info strength of a password", "Strong")],
                                veryStrong: [1, Kirigami.Theme.positiveTextColor, KI18n.i18nc("@info strength of a password", "Very strong")]
                            })
                        readonly property var level: levels[generator.analysis.strength] || null
                        Layout.fillWidth: true
                        opacity: level ? 1 : 0
                        spacing: Kirigami.Units.smallSpacing

                        Controls.Label {
                            text: strength.level ? strength.level[2] : ""
                            color: strength.level ? strength.level[1] : Kirigami.Theme.textColor
                            Controls.ToolTip.visible: strengthHover.hovered && !!strength.level
                            Controls.ToolTip.text: KI18n.i18ncp("@info:tooltip strength of a password", "%1 bit", "%1 bits", generator.analysis.bits || 0)
                            HoverHandler {
                                id: strengthHover
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: Kirigami.Units.smallSpacing
                            radius: height / 2
                            color: Qt.alpha(Kirigami.Theme.textColor, 0.1)
                            Rectangle {
                                height: parent.height
                                radius: height / 2
                                width: parent.width * (strength.level ? strength.level[0] : 0)
                                color: strength.level ? strength.level[1] : "transparent"
                                Behavior on width {
                                    NumberAnimation {
                                        duration: Kirigami.Units.longDuration
                                        easing.type: Easing.OutCubic
                                    }
                                }
                                Behavior on color {
                                    ColorAnimation {
                                        duration: Kirigami.Units.longDuration
                                    }
                                }
                            }
                        }
                    }
                    Controls.Button {
                        id: anotherButton
                        Layout.alignment: Qt.AlignBottom
                        text: KI18n.i18nc("@action:button", "Generate Another")
                        icon.name: "view-refresh"
                        enabled: !!generator.analysis.usable
                        onClicked: generator.another()
                    }
                }
            }
        }

        // The choices.
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: choices.implicitHeight
            radius: Kirigami.Units.cornerRadius
            color: "transparent"
            border.width: 1
            border.color: generator.cardBorder

            ColumnLayout {
                id: choices
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: generator.cardPadding
                    spacing: Kirigami.Units.largeSpacing
                    Controls.Label {
                        text: generator.kind === "passphrase" ? KI18n.i18nc("@label:slider", "Words") : KI18n.i18nc("@label:slider", "Length")
                    }
                    Controls.Slider {
                        id: sizeSlider
                        readonly property var range: ({
                                password: [8, 64],
                                passphrase: [3, 10],
                                pin: [4, 12]
                            })[generator.kind]
                        Layout.fillWidth: true
                        // A few websites only accept less.
                        from: Math.min(range[0], generator.analysis.size || range[0])
                        to: range[1]
                        stepSize: 1
                        snapMode: Controls.Slider.SnapAlways
                        Kirigami.StyleHints.tickMarkStepSize: -1
                        Accessible.name: generator.kind === "passphrase" ? KI18n.i18n("Number of words") : KI18n.i18n("Password length")
                        onPressedChanged: generator.showSize()
                        onMoved: {
                            const chosenSize = Math.round(value);
                            if (chosenSize === generator.size)
                                return;
                            generator.size = chosenSize;
                            generator.request();
                        }
                    }
                    Controls.Label {
                        Layout.preferredWidth: Math.ceil(sizeMetrics.advanceWidth)
                        horizontalAlignment: Text.AlignRight
                        font.weight: Font.DemiBold
                        text: generator.analysis.size || Math.round(sizeSlider.value)
                        TextMetrics {
                            id: sizeMetrics
                            font.weight: Font.DemiBold
                            text: "00"
                        }
                    }
                }
                Controls.Label {
                    Layout.fillWidth: true
                    Layout.margins: generator.cardPadding
                    Layout.topMargin: 0
                    visible: backend.overlong
                    wrapMode: Text.Wrap
                    font: Kirigami.Theme.smallFont
                    color: Kirigami.Theme.neutralTextColor
                    text: KI18n.i18nc("@info", "Some websites ignore the end of a password this long.")
                }
                Kirigami.Separator {
                    Layout.fillWidth: true
                    visible: characterRow.visible
                }
                RowLayout {
                    id: characterRow
                    Layout.fillWidth: true
                    Layout.margins: generator.cardPadding
                    visible: generator.kind === "password"
                    uniformCellSizes: true
                    spacing: Kirigami.Units.largeSpacing
                    Kirigami.Chip {
                        id: uppercaseChip
                        Layout.fillWidth: true
                        text: KI18n.i18nc("@option:check", "Uppercase")
                        closable: false
                        checked: true
                        onToggled: generator.request()
                    }
                    Kirigami.Chip {
                        id: digitsChip
                        Layout.fillWidth: true
                        text: KI18n.i18nc("@option:check", "Digits")
                        closable: false
                        checked: true
                        onToggled: generator.request()
                    }
                    Kirigami.Chip {
                        id: symbolsChip
                        Layout.fillWidth: true
                        text: KI18n.i18nc("@option:check", "Symbols")
                        closable: false
                        checked: true
                        onToggled: generator.request()
                    }
                }
                Kirigami.Separator {
                    Layout.fillWidth: true
                    visible: languageRow.visible
                }
                RowLayout {
                    id: languageRow
                    Layout.fillWidth: true
                    Layout.margins: generator.cardPadding
                    visible: generator.languages.length > 1
                    spacing: Kirigami.Units.largeSpacing
                    Controls.Label {
                        Layout.fillWidth: true
                        text: languageField.Accessible.name
                    }
                    Controls.ComboBox {
                        id: languageField
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                        model: generator.languages
                        textRole: "label"
                        valueRole: "id"
                        Accessible.name: generator.kind === "passphrase" ? KI18n.i18nc("@label:listbox of the words of a passphrase", "Language") : KI18n.i18nc("@label:listbox which alphabet a password uses", "Letters")
                        onModelChanged: generator.showLanguage()
                        onActivated: index => {
                            const changed = Object.assign({}, generator.chosen);
                            changed[generator.kind] = generator.languages[index].id;
                            generator.chosen = changed;
                            generator.ownLetters = true;
                            generator.request();
                        }
                    }
                }
                Kirigami.Separator {
                    Layout.fillWidth: true
                    visible: siteRow.visible
                }
                RowLayout {
                    id: siteRow
                    Layout.fillWidth: true
                    Layout.margins: generator.cardPadding
                    visible: !!generator.analysis.site
                    spacing: Kirigami.Units.largeSpacing
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Controls.Label {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: KI18n.i18nc("@option:check %1 is a website", "Follow the rules of %1", generator.analysis.site || "")
                        }
                        Controls.Label {
                            Layout.fillWidth: true
                            visible: text.length > 0
                            wrapMode: Text.Wrap
                            font: Kirigami.Theme.smallFont
                            color: Kirigami.Theme.neutralTextColor
                            text: generator.analysis.reduced ? generator.analysis.message : generator.analysis.lettersInDoubt ? KI18n.i18nc("@info", "The website may not accept these letters.") : ""
                        }
                    }
                    Controls.Switch {
                        id: followSiteSwitch
                        checked: true
                        Accessible.name: KI18n.i18nc("@option:check %1 is a website", "Follow the rules of %1", generator.analysis.site || "")
                        onToggled: generator.request()
                    }
                }
            }
        }
    }

    footer: PanelFooter {
        headerHeight: Kirigami.Units.gridUnit * 2.5
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.largeSpacing
            Controls.Button {
                id: historyButton
                text: KI18n.i18nc("@action:button the passwords generated before", "History")
                icon.name: "view-history"
                onClicked: generator.historyRequested()
            }
            Item {
                Layout.fillWidth: true
            }
            Controls.Button {
                id: cancelButton
                text: KI18n.i18nc("@action:button", "Cancel")
                icon.name: "dialog-cancel"
                onClicked: generator.close()
            }
            AccentButton {
                id: useButton
                Layout.preferredHeight: cancelButton.implicitHeight
                text: generator.analysis.reduced ? KI18n.i18nc("@action:button use a weaker password", "Use Anyway") : KI18n.i18nc("@action:button use the password on screen", "Use")
                icon.name: "dialog-ok-apply"
                enabled: !!generator.analysis.usable
                onClicked: generator.use()
            }
        }
    }
}
