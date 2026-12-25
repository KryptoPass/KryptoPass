import QtQuick

// The list side of the Rust controller, with the records given by the test.
QtObject {
    property var entryRecords: []
    property var folderRecords: []
    property string detailJson: ""
    property string versionJson: ""
    property string conflictJson: ""
    property string errorMessage: ""
    property string loadError: ""
    property bool locked: false
    property bool busy: false
    property bool detailBusy: false
    property bool editorBusy: false
    property bool saving: false
    property var resolved: []
    signal entrySaved(string id)
    signal folderSaved(string id)

    function selectEntry(id) {
    }
    function resolveConflict(choices) {
        resolved = resolved.concat([choices]);
    }
    function closeConflict() {
        conflictJson = "";
    }
    function toggleConflictValue(key) {
    }
}
