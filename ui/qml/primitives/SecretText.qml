import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

// A secret in sight, with digits and symbols in other colors, so that O and 0
// or l and 1 are told apart.
Controls.Label {
    id: root

    property string secret: ""
    // The link colors, closer to the text so that they stay readable.
    readonly property color digitColor: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.linkColor, Kirigami.Theme.textColor, 0.25)
    readonly property color symbolColor: Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.visitedLinkColor, Kirigami.Theme.textColor, 0.4)

    function colorOf(character: string): color {
        if (character >= "0" && character <= "9")
            return digitColor;
        // Kana, hangul and hanzi are letters without case.
        const letter = character.toLowerCase() !== character.toUpperCase() || character >= "\u3040";
        return letter || character === " " ? Kirigami.Theme.textColor : symbolColor;
    }
    function painted(text: string): string {
        const entities = {
            "&": "&amp;",
            "<": "&lt;",
            ">": "&gt;"
        };
        // The words of a passphrase begin with a capital: a line may only end before one.
        const breaks = wrapMode === Text.Wrap;
        return Array.from(text).map((character, index) => {
            const starts = breaks && index > 0 && character !== character.toLowerCase();
            return `${starts ? "\u200b" : ""}<font color="${colorOf(character)}">${entities[character] || character}</font>`;
        }).join("");
    }

    text: painted(secret)
    textFormat: Text.StyledText
    font.family: Kirigami.Theme.fixedWidthFont.family
    Accessible.name: secret
}
