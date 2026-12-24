pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami

Item {
    id: root

    property var entryIcon: null
    property url imageSource: ""
    property string fallbackIcon: "document-encrypted"
    property bool selected: false
    property int iconSize: Kirigami.Units.iconSizes.smallMedium
    readonly property bool favicon: entryIcon?.kind === "favicon"
    /// Site and custom images, not theme icons, which already follow the palette.
    readonly property bool raster: image.status === Image.Ready || (favicon && imageSource.toString().length > 0)
    readonly property bool darkTheme: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark

    // The same faint halo for every image, in the opposite tone of the theme: invisible
    // around icons that already contrast, it outlines a black logo on a dark background.
    layer.enabled: raster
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

    Image {
        id: image
        anchors.centerIn: parent
        width: Math.min(root.width, root.iconSize)
        height: Math.min(root.height, root.iconSize)
        source: root.entryIcon?.kind === "theme" || root.favicon ? "" : root.imageSource
        sourceSize: Qt.size(Math.ceil(root.iconSize * Screen.devicePixelRatio), Math.ceil(root.iconSize * Screen.devicePixelRatio))
        asynchronous: true
        fillMode: Image.PreserveAspectFit
        visible: status === Image.Ready
        Accessible.ignored: true
    }
    Kirigami.Icon {
        anchors.fill: parent
        source: root.entryIcon?.kind === "theme" ? root.entryIcon.name : root.favicon && root.imageSource.toString().length > 0 ? root.imageSource : root.fallbackIcon
        fallback: root.fallbackIcon
        placeholder: root.fallbackIcon
        selected: root.selected
        isMask: root.entryIcon?.kind === "theme" && root.entryIcon.name.endsWith("-symbolic")
        color: root.selected ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
        visible: image.status !== Image.Ready
        Accessible.ignored: true
    }
}
