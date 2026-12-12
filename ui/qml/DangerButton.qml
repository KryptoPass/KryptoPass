import QtQuick
import QtQuick.Controls as Controls
import org.kde.kirigami as Kirigami

/// A button for an action that cannot be undone. Its icon says the state:
/// red while the action is available, orange while something blocks it, so
/// the row with a different color is where the reason is.
Controls.Button {
    id: button
    /// Something prevents the action; the button stays clickable to explain why.
    property bool blocked: false
    property string dangerIcon: "edit-delete"
    icon.name: blocked ? "dialog-warning" : dangerIcon
    icon.color: blocked ? Kirigami.Theme.neutralTextColor : Kirigami.Theme.negativeTextColor
}
