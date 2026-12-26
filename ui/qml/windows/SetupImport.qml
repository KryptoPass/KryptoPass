import QtQuick

// Adds the file chosen in the first run to the new vault, without asking again.
QtObject {
    id: root

    required property var controller
    /// The vault is open and nothing else is using it.
    property bool vaultReady: false
    property string vaultKey: ""

    /// What the setup left: `url`, `importerId`, `summaryJson` and `items`.
    property var request: null
    property string stage: ""

    signal finished(var request)
    /// The file changed, moved or was refused: the person decides in the import window.
    signal failed(var request)

    onVaultReadyChanged: advance()
    onRequestChanged: advance()

    function advance() {
        if (!request || !vaultReady || controller.busy)
            return;
        if (stage === "") {
            stage = "reading";
            controller.review(request.url, request.importerId);
            // A refused file fails without starting to read.
            if (!controller.busy)
                fail();
        } else if (stage === "reading") {
            // Only what the person saw is added on their behalf.
            if (!controller.reviewed || controller.summaryJson !== request.summaryJson) {
                fail();
                return;
            }
            stage = "importing";
            controller.importReviewed(JSON.stringify([vaultKey]));
            if (!controller.busy)
                fail();
        } else if (controller.errorMessage) {
            fail();
        }
    }

    function fail() {
        const failedRequest = request;
        console.warn("First run: the import stopped while " + stage);
        clear();
        failed(failedRequest);
    }

    function clear() {
        stage = "";
        request = null;
    }

    /// The vault was locked and the controller emptied: start over once it opens.
    function interrupt() {
        stage = "";
    }

    readonly property Connections watcher: Connections {
        target: root.controller
        function onBusyChanged() {
            // The result arrives right after, in the same turn.
            if (!root.controller.busy)
                Qt.callLater(root.advance);
        }
        function onImportCompleted() {
            if (root.stage !== "importing")
                return;
            const done = root.request;
            root.clear();
            root.finished(done);
        }
    }
}
