import QtQuick

// Matches every id the test lists, whatever the query.
QtObject {
    property int generation: 0
    property bool building: false
    property bool incomplete: false
    property bool queryRejected: false
    property var matches: []

    function poll() {
    }
    function matchingIds(query) {
        return matches;
    }
}
