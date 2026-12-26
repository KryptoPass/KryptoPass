import QtQuick

// The key side of the Rust controller: a key operation succeeds at once.
QtObject {
    property bool busy: false
    property bool operationBusy: false
    property var keyRecords: []
    property string status: ""
    property string loadError: ""
    property string operationError: ""
    property string catalogError: ""
    property string onlineSettings: "{\"enabled\":false,\"keyservers\":[]}"
    property string keyAvailability: "{}"
    property string identityCatalog: "{}"
    property string identityHealth: "{}"
    signal operationFinished(string fingerprint, string message)
    signal operationFailed(string message)
    signal catalogSaved
    signal protectionChecked(string fingerprint, string protection)
    signal publicKeyReady(string armored)
    signal sshPublicKeyReady(string publicKey)

    function runOperation(request) {
        operationFinished("0123456789ABCDEF0123456789ABCDEF01234567", "");
    }
    function checkProtection(fingerprint) {
        protectionChecked(fingerprint, "passphrase");
    }
    function clearOperationError() {
    }
    function refreshKeys() {
    }
    function matchesSearch(query, metadata) {
        return true;
    }
}
