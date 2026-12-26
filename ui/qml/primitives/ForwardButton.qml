import QtQuick
import QtQuick.Controls as Controls

// Goes on to the next page: its arrow comes after the text, on the side it points to.
Controls.Button {
    icon.name: "go-next"
    LayoutMirroring.enabled: Application.layoutDirection === Qt.LeftToRight
}
