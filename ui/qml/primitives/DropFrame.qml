import QtQuick
import QtQuick.Shapes
import org.kde.kirigami as Kirigami

// Dashed outline of an area that takes a dropped file; the accent while one is over it.
Shape {
    id: root

    property bool active: false

    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeWidth: 1.5
        strokeColor: root.active ? Kirigami.Theme.highlightColor : Kirigami.ColorUtils.linearInterpolation(Kirigami.Theme.backgroundColor, Kirigami.Theme.textColor, 0.35)
        strokeStyle: ShapePath.DashLine
        dashPattern: [4, 3]
        fillColor: root.active ? Qt.alpha(Kirigami.Theme.highlightColor, 0.1) : "transparent"

        PathRectangle {
            // Half the line would be cut off at the edge.
            x: 1
            y: 1
            width: root.width - 2
            height: root.height - 2
            radius: Kirigami.Units.cornerRadius
        }
    }
}
