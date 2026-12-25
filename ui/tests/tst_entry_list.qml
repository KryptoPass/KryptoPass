pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls as Controls
import QtTest
import org.kryptopass.desktop

TestCase {
    id: testCase
    name: "EntryList"
    width: 900
    height: 600
    visible: true
    when: windowShown

    Component {
        id: storeComponent
        SecretStore {}
    }
    Component {
        id: paneComponent
        FocusScope {
            id: scope
            required property var store
            property alias pane: pane
            property alias field: field
            anchors.fill: parent
            Controls.TextField {
                id: field
            }
            FocusScope {
                id: host
                objectName: "host"
                anchors.fill: parent
                anchors.topMargin: 60
                EntryListPane {
                    id: pane
                    anchors.fill: parent
                    focus: true
                    activeStore: scope.store
                    storeAdapter: scope.store
                    keyStore: null
                    keysMode: false
                    contextMenuEnabled: true
                    entryDraggingEnabled: false
                    searchEnabled: true
                    scopeTitle: "List"
                    headerHeight: 40
                    newEntryAction: null
                    onSelectionRequested: id => scope.store.selectedId = id
                }
            }
        }
    }
    Component {
        id: searchComponent
        ScopedSearchField {
            width: 400
        }
    }
    Component {
        id: conflictComponent
        ConflictDialog {}
    }

    function entry(id, extra) {
        return JSON.stringify(Object.assign({
            id: id,
            title: id,
            kind: "login",
            folder: "",
            favorite: false,
            trashed: false
        }, extra || {}));
    }

    function makeStore() {
        const store = createTemporaryObject(storeComponent, testCase);
        verify(store);
        store.controller.folderRecords = [JSON.stringify({
                id: "work",
                name: "Work",
                parent: "",
                position: 0
            })];
        store.controller.entryRecords = [entry("a", {
                folder: "work"
            }), entry("b", {
                favorite: true
            }), entry("c"), entry("d", {
                trashed: true
            })];
        store.searchController.matches = ["a", "b", "c", "d"];
        return store;
    }

    function ids(store) {
        return store.visibleEntries.map(item => item.id).join("");
    }

    function trash(store, id) {
        store.controller.entryRecords = store.controller.entryRecords.map(record => {
            const item = JSON.parse(record);
            if (item.id === id)
                item.trashed = true;
            return JSON.stringify(item);
        });
    }

    function test_trashing_leaves_nothing_selected() {
        const store = makeStore();
        compare(store.selectedId, "a");
        store.selectedId = "b";
        trash(store, "b");
        compare(store.selectedId, "");
        compare(store.selected, null);
        // Another change of the list, as Sync brings, selects nothing either.
        store.controller.entryRecords = store.controller.entryRecords.concat([entry("e")]);
        compare(store.selectedId, "");
        compare(store.besideDeparted(1).id, "c");
        compare(store.besideDeparted(-1).id, "a");
        store.selectScope("favorites");
        compare(store.selectedId, "");
        store.selectScope("all");
        compare(store.selectedId, "a");
    }

    function test_search_says_where_it_looks() {
        const store = makeStore();
        store.selectScope("favorites");
        compare(store.listScope, "favorites");
        compare(ids(store), "b");
        store.query = "x";
        compare(store.listScope, "all");
        compare(ids(store), "abc");
        store.selectScope("favorites");
        compare(store.listScope, "favorites");
        compare(ids(store), "b");
        store.selectScope("work");
        compare(ids(store), "a");
        store.selectScope("trash");
        compare(store.listScope, "trash");
        compare(ids(store), "d");
        store.searchWholeVault();
        compare(store.listScope, "all");
        compare(ids(store), "abc");
        store.searchScope = "work";
        store.controller.folderRecords = [];
        compare(store.searchScope, "all");
        store.query = "";
        compare(store.listScope, "all");
    }

    function test_the_selection_follows_the_keys_only() {
        const store = makeStore();
        const scene = createTemporaryObject(paneComponent, testCase, {
            store: store
        });
        verify(scene);
        waitForRendering(scene);
        scene.field.forceActiveFocus();
        // What Escape does: the focus goes to the pane, and reaches the list.
        findHost(scene).forceActiveFocus();
        keyClick(Qt.Key_Down);
        compare(store.selectedId, "b");
        trash(store, "b");
        wait(50);
        compare(store.selectedId, "");
        keyClick(Qt.Key_Down);
        compare(store.selectedId, "c");
        keyClick(Qt.Key_Up);
        compare(store.selectedId, "a");
        keyClick(Qt.Key_Up);
        compare(store.selectedId, "a");
        scene.destroy();
        wait(0);
    }

    function findHost(scene) {
        return findChild(scene, "host");
    }

    function test_the_search_buttons_work_from_the_keyboard() {
        const field = createTemporaryObject(searchComponent, testCase, {
            text: "query"
        });
        verify(field);
        waitForRendering(field);
        field.forceActiveFocus();
        const clear = findChild(field, "searchClearButton");
        const scope = findChild(field, "searchScopeButton");
        verify(scope.activeFocusOnTab);
        verify(clear.activeFocusOnTab);
        clear.forceActiveFocus(Qt.TabFocusReason);
        keyClick(Qt.Key_Return);
        compare(field.text, "");
        verify(field.activeFocus);
        verify(!clear.visible);
        field.text = "query";
        mouseClick(clear);
        compare(field.text, "");
    }

    function test_a_failed_merge_keeps_the_choices() {
        const store = makeStore();
        const dialog = createTemporaryObject(conflictComponent, testCase, {
            storeAdapter: store
        });
        verify(dialog);
        store.controller.conflictJson = JSON.stringify({
            id: "a",
            title: "a",
            rows: [
                {
                    key: "title",
                    label: "Name",
                    concealed: false,
                    revealed: false,
                    suggested: "",
                    ours: "one",
                    theirs: "two"
                }
            ]
        });
        tryCompare(dialog, "opened", true);
        dialog.choose("title", "theirs");
        let save = null;
        for (let index = 0; index < dialog.footer.count; ++index) {
            const button = dialog.footer.itemAt(index);
            if (button.text === "Save Choice")
                save = button;
        }
        verify(save);
        verify(save.enabled);
        save.click();
        compare(store.controller.resolved, ['{"title":"theirs"}']);
        store.controller.errorMessage = "Not saved";
        verify(dialog.opened);
        compare(dialog.choices.title, "theirs");
        store.controller.conflictJson = "";
        tryCompare(dialog, "opened", false);
        dialog.destroy();
        wait(0);
    }
}
