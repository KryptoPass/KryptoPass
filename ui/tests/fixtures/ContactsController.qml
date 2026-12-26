import QtQuick

// The people side of the Rust controller, with nobody in it.
QtObject {
    property bool busy: false
    property var contactRecords: []
    property var recipientCandidates: []
    property string errorMessage: ""

    function chooseContactForKey(fingerprint) {
    }
}
