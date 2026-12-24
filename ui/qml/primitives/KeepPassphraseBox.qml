import QtQuick
import QtQuick.Controls as Controls
import org.kde.ki18n

/// How long gpg-agent may keep the passphrase of a key.
Controls.ComboBox {
    id: root
    /// Stored form of `Retention` (kp-keystate).
    property string keep: "gnupg"
    signal chosen(string keep)
    textRole: "text"
    valueRole: "value"
    model: [
        {
            text: KI18n.i18nc("@item:inlistbox when to ask for a passphrase", "Every time"),
            value: "each-use"
        },
        {
            text: KI18n.i18ncp("@item:inlistbox when to ask for a passphrase", "After %1 minute", "After %1 minutes", 1),
            value: "minutes-1"
        },
        {
            text: KI18n.i18ncp("@item:inlistbox when to ask for a passphrase", "After %1 minute", "After %1 minutes", 5),
            value: "minutes-5"
        },
        {
            text: KI18n.i18ncp("@item:inlistbox when to ask for a passphrase", "After %1 minute", "After %1 minutes", 10),
            value: "minutes-10"
        },
        {
            text: KI18n.i18nc("@item:inlistbox when to ask for a passphrase", "When the vault locks"),
            value: "on-lock"
        },
        {
            text: KI18n.i18nc("@item:inlistbox when to ask for a passphrase", "As GnuPG decides"),
            value: "gnupg"
        }
    ]
    Accessible.name: KI18n.i18n("Ask for the passphrase again")
    // The user's choice breaks a binding on currentIndex; this one survives it.
    function sync() {
        currentIndex = indexOfValue(keep);
    }
    onKeepChanged: sync()
    Component.onCompleted: sync()
    onActivated: chosen(currentValue)
}
