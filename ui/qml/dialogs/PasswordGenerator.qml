pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami
import org.kde.ki18n
import org.kryptopass.desktop as Backend

Controls.Dialog {
    id: generator

    required property real windowWidth
    property string operationError: ""
    /// Of the item the password is for.
    property var addresses: []
    /// The length on screen is the user's, not the one of the profile.
    property bool ownSize: false
    readonly property var analysis: JSON.parse(backend.analysisJson || "{}")
    readonly property var profiles: JSON.parse(backend.profilesJson || "[]")
    readonly property string kind: profiles[profileField.currentIndex]?.kind || "password"
    readonly property bool words: kind === "passphrase"

    signal generated(string value)

    anchors.centerIn: parent
    width: Math.min(Kirigami.Units.gridUnit * 30, windowWidth - Kirigami.Units.gridUnit * 4)
    modal: true
    title: KI18n.i18nc("@title:window", "Generate Password")
    closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside

    function openGenerator(itemAddresses) {
        operationError = "";
        addresses = Array.from(itemAddresses || []);
        ownSize = false;
        followSiteField.checked = true;
        backend.prepare();
        profileField.currentIndex = Math.max(0, profiles.findIndex(profile => profile.id === backend.profile));
        analyze();
        open();
    }

    function analyze() {
        const classes = {
            lowercase: lowercaseField,
            uppercase: uppercaseField,
            digits: digitsField,
            symbols: symbolsField
        };
        backend.analyze(JSON.stringify({
            profile: profiles[profileField.currentIndex]?.id || "",
            size: ownSize ? sizeField.value : 0,
            without: kind === "password" ? Object.keys(classes).filter(name => !classes[name].checked) : [],
            excluded: words ? "" : excludedField.text,
            addresses: addresses,
            followSite: followSiteField.checked
        }));
    }

    onAnalysisChanged: {
        if (!ownSize && analysis.size)
            sizeField.value = analysis.size;
    }
    onClosed: {
        operationError = "";
        addresses = [];
        excludedField.clear();
    }

    Backend.GeneratorController {
        id: backend
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: !!text
            type: generator.operationError || !generator.analysis.usable ? Kirigami.MessageType.Error : Kirigami.MessageType.Warning
            text: generator.operationError || generator.analysis.message || ""
        }

        RowLayout {
            Layout.fillWidth: true
            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@label:listbox", "Profile")
            }
            Controls.ComboBox {
                id: profileField
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                model: generator.profiles
                textRole: "label"
                valueRole: "id"
                Accessible.name: KI18n.i18nc("@label:listbox", "Profile")
                onActivated: {
                    generator.ownSize = false;
                    generator.analyze();
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Controls.Label {
                text: generator.words ? KI18n.i18nc("@label:spinbox", "Words") : KI18n.i18nc("@label:spinbox", "Length")
            }
            Controls.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignRight
                rightPadding: Kirigami.Units.largeSpacing
                visible: !!generator.analysis.usable
                color: Kirigami.Theme.disabledTextColor
                text: KI18n.i18ncp("@info entropy of the password", "%1 bit", "%1 bits", generator.analysis.bits || 0)
            }
            Item {
                Layout.fillWidth: true
                visible: !generator.analysis.usable
            }
            Controls.SpinBox {
                id: sizeField
                from: generator.words ? 3 : 4
                to: generator.words ? 24 : 256
                value: 20
                editable: true
                live: true
                Accessible.name: generator.words ? KI18n.i18n("Number of words") : KI18n.i18n("Password length")
                onValueModified: {
                    generator.ownSize = true;
                    generator.analyze();
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            visible: generator.kind === "password"
            spacing: Kirigami.Units.smallSpacing
            Controls.CheckBox {
                id: lowercaseField
                text: KI18n.i18nc("@option:check", "Lowercase")
                checked: true
                onToggled: generator.analyze()
            }
            Controls.CheckBox {
                id: uppercaseField
                text: KI18n.i18nc("@option:check", "Uppercase")
                checked: true
                onToggled: generator.analyze()
            }
            Controls.CheckBox {
                id: digitsField
                text: KI18n.i18nc("@option:check", "Digits")
                checked: true
                onToggled: generator.analyze()
            }
            Controls.CheckBox {
                id: symbolsField
                text: KI18n.i18nc("@option:check", "Symbols")
                checked: true
                onToggled: generator.analyze()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: !generator.words
            Controls.Label {
                Layout.fillWidth: true
                text: KI18n.i18nc("@label:textbox", "Excluded characters")
            }
            Controls.TextField {
                id: excludedField
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                Accessible.name: KI18n.i18n("Excluded characters")
                onTextEdited: generator.analyze()
            }
        }

        Controls.CheckBox {
            id: followSiteField
            Layout.fillWidth: true
            visible: !!generator.analysis.site
            text: KI18n.i18nc("@option:check %1 is a website", "Follow the password rules of %1", generator.analysis.site || "")
            checked: true
            onToggled: generator.analyze()
        }
    }

    footer: RowLayout {
        Controls.Button {
            text: KI18n.i18nc("@action:button", "Cancel")
            onClicked: generator.close()
        }
        Item {
            Layout.fillWidth: true
        }
        Controls.Button {
            text: generator.analysis.reduced ? KI18n.i18nc("@action:button generate a weaker password", "Generate Anyway") : KI18n.i18nc("@action:button", "Generate")
            icon.name: "tools-wizard"
            enabled: !backend.busy && !!generator.analysis.usable
            onClicked: {
                const value = backend.generate();
                if (!value) {
                    generator.operationError = KI18n.i18n("The password could not be generated.");
                    return;
                }
                generator.generated(value);
                generator.close();
            }
        }
    }
}
