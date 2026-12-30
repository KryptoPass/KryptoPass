pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kryptopass.desktop

/// The icon of an item: its image if there is one, or an icon of the theme.
Item {
    id: root

    /// The `iconSource` of the item.
    property string imageSource: ""
    /// The name of the one shown without an image.
    property string fallbackIcon: "document-encrypted"
    property bool selected: false
    property int iconSize: Kirigami.Units.iconSizes.smallMedium
    readonly property color textColor: selected ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
    readonly property bool darkTheme: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property bool pictured: imageSource.length > 0 && drawnSource === imageSource
    /// The source of the image on screen, which another color or a newer one replaces without a gap.
    property string drawnSource: ""
    /// How many times it changed since it is shown here.
    property int revision: 0

    // The same faint halo for every image, in the opposite tone of the theme: invisible
    // around icons that already contrast, it outlines a black logo on a dark background.
    layer.enabled: pictured
    layer.effect: MultiEffect {
        shadowEnabled: true
        shadowColor: root.darkTheme ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.45)
        shadowBlur: 0.18
        blurMax: 8
        shadowHorizontalOffset: 0
        shadowVerticalOffset: 0
        autoPaddingEnabled: true
    }

    implicitWidth: iconSize
    implicitHeight: iconSize
    Accessible.ignored: true

    Connections {
        target: EntryIcons
        function onChanged(ends) {
            if (ends.some(end => root.imageSource.endsWith(end)))
                root.revision++;
        }
    }

    Image {
        id: image
        anchors.centerIn: parent
        width: Math.min(root.width, root.iconSize)
        height: Math.min(root.height, root.iconSize)
        source: root.imageSource ? `${root.imageSource}?${root.textColor.toString().slice(-6)}.${root.revision}` : ""
        sourceSize: Qt.size(Math.ceil(root.iconSize * Screen.devicePixelRatio), Math.ceil(root.iconSize * Screen.devicePixelRatio))
        asynchronous: true
        // Qt would keep the pixels after the vault locks.
        cache: false
        retainWhileLoading: true
        fillMode: Image.PreserveAspectFit
        visible: root.pictured
        Accessible.ignored: true
        onStatusChanged: {
            if (status === Image.Ready)
                root.drawnSource = root.imageSource;
            else if (status !== Image.Loading)
                root.drawnSource = "";
        }
    }
    Kirigami.Icon {
        anchors.fill: parent
        source: root.fallbackIcon
        selected: root.selected
        isMask: root.fallbackIcon.endsWith("-symbolic")
        color: root.textColor
        // Not while the image comes, which is a moment: it would blink.
        visible: !root.pictured && image.status !== Image.Loading
        Accessible.ignored: true
    }
}
