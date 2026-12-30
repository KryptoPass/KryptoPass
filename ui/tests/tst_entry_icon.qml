pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import org.kde.kirigami as Kirigami
import org.kryptopass.desktop

TestCase {
    id: testCase
    name: "EntryIcon"
    width: 160
    height: 160
    visible: true
    when: windowShown

    readonly property real devicePixelRatio: Screen.devicePixelRatio
    readonly property string missingSource: "image://org.kryptopass.icons/normal/site/missing.example.invalid"

    Component {
        id: iconComponent
        EntryIcon {}
    }

    function init() {
        failOnWarning(/Binding loop|TypeError|ReferenceError|Unable to assign/);
    }

    function imageOf(icon) {
        return icon.children.find(item => item instanceof Image);
    }

    function fallbackOf(icon) {
        return icon.children.find(item => item instanceof Kirigami.Icon);
    }

    function createIcon(properties) {
        const icon = createTemporaryObject(iconComponent, testCase, properties);
        verify(icon !== null);
        return icon;
    }

    function test_without_an_image_the_theme_icon_is_shown() {
        for (const source of ["", missingSource]) {
            const icon = createIcon({
                imageSource: source,
                fallbackIcon: "folder"
            });
            const fallback = fallbackOf(icon);
            tryCompare(fallback, "visible", true);
            compare(fallback.source.toString(), "folder");
            compare(icon.pictured, false);
        }
    }

    function test_the_address_carries_the_color_of_the_text_and_the_revision() {
        const icon = createIcon({
            imageSource: missingSource
        });
        const start = `${missingSource}?`;
        const source = imageOf(icon).source.toString();
        verify(source.startsWith(start));
        verify(/^[0-9a-f]{6}\.0$/.test(source.slice(start.length)));
        icon.revision++;
        verify(imageOf(icon).source.toString().endsWith(".1"));
    }

    function test_the_image_is_asked_for_at_the_size_on_screen() {
        const icon = createIcon({
            imageSource: missingSource,
            iconSize: 16
        });
        const image = imageOf(icon);
        for (const size of [16, 32, 24]) {
            icon.iconSize = size;
            const pixels = Math.ceil(size * devicePixelRatio);
            tryCompare(image, "sourceSize", Qt.size(pixels, pixels));
            compare(icon.implicitWidth, size);
            compare(icon.implicitHeight, size);
        }
    }
}
