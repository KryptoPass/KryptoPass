pragma ComponentBehavior: Bound
import QtQuick
import org.kryptopass.desktop
import org.kde.ki18n

QtObject {
    id: store

    readonly property SecretsController controller: SecretsController {}
    readonly property SearchController searchController: SearchController {}
    property string scope: "all"
    property string query: ""
    // While a query is present the list searches the whole vault by default, so a
    // folder selection is not a wall. "all" is the whole vault; a folder id limits
    // the search to it. It resets when the query clears, returning to `scope`.
    property string searchScope: "all"
    property string selectedId: ""
    property bool navigatingToEntry: false
    property bool sortDescending: false
    readonly property string errorMessage: controller.errorMessage
    readonly property bool busy: controller.busy || controller.detailBusy || controller.editorBusy || controller.saving
    readonly property var kindOptions: EntryTypes.options
    readonly property var entries: parseRecords(controller.entryRecords)
    readonly property var folders: parseRecords(controller.folderRecords)
    readonly property var selected: visibleEntries.find(entry => entry.id === selectedId) || null
    readonly property var detail: parseRecord(controller.detailJson)
    readonly property var historyVersion: parseRecord(controller.versionJson)
    readonly property var searchMatches: {
        const generation = searchController.generation;
        if (!query.trim())
            return null;
        const ids = Object.create(null);
        for (const id of Array.from(searchController.matchingIds(query)))
            ids[id] = true;
        return {
            generation: generation,
            ids: ids
        };
    }
    /// Matches of the current search across every item outside the trash.
    readonly property int matchesEverywhere: searchMatches ? entries.filter(entry => !entry.trashed && !!searchMatches.ids[entry.id]).length : 0
    readonly property var visibleEntries: {
        // A query searches the whole vault by default, narrowed only by the search
        // scope; the trash view keeps searching the trash. With no query the sidebar
        // scope rules, as before.
        const effectiveScope = searchMatches ? (scope === "trash" ? "trash" : searchScope) : scope;
        const filtered = entries.filter(entry => {
            if (effectiveScope === "trash" ? !entry.trashed : entry.trashed)
                return false;
            if (effectiveScope === "favorites" && !entry.favorite)
                return false;
            if (!["all", "favorites", "trash"].includes(effectiveScope) && entry.folder !== effectiveScope)
                return false;
            return !searchMatches || !!searchMatches.ids[entry.id];
        });
        return filtered.sort((left, right) => {
            const result = left.title.localeCompare(right.title, undefined, {
                sensitivity: "base",
                numeric: true
            }) || left.id.localeCompare(right.id);
            return sortDescending ? -result : result;
        });
    }

    readonly property Timer searchPoll: Timer {
        interval: 80
        repeat: true
        running: !store.controller.locked
        onTriggered: store.searchController.poll()
    }

    readonly property var folderRows: {
        const rows = [];
        const visited = Object.create(null);
        const orderedFolders = folders.slice().sort((left, right) => (left.position - right.position) || left.name.localeCompare(right.name, undefined, {
                sensitivity: "base",
                numeric: true
            }) || left.id.localeCompare(right.id));
        const walk = (parentId, depth) => {
            if (depth > orderedFolders.length)
                return;
            for (const folder of orderedFolders) {
                if (folder.parent !== parentId || visited[folder.id])
                    continue;
                visited[folder.id] = true;
                rows.push({
                    id: folder.id,
                    parent: folder.parent || "",
                    name: folder.name,
                    depth: depth,
                    icon: folder.icon || "folder",
                    color: folder.color || "transparent"
                });
                walk(folder.id, depth + 1);
            }
        };
        walk("", 0);
        return rows;
    }

    function canMoveFolder(id, parentId) {
        if (!folders.some(folder => folder.id === id))
            return false;
        let current = parentId;
        const visited = Object.create(null);
        while (current) {
            if (current === id || visited[current])
                return false;
            visited[current] = true;
            const folder = folders.find(candidate => candidate.id === current);
            if (!folder)
                return false;
            current = folder.parent || "";
        }
        return true;
    }

    function parseRecords(records) {
        const parsed = [];
        for (const record of Array.from(records || [])) {
            try {
                parsed.push(JSON.parse(record));
            } catch (error) {
                console.warn("Ignoring an invalid metadata record from SecretsController");
            }
        }
        return parsed;
    }

    function parseRecord(record) {
        if (!record)
            return null;
        try {
            return JSON.parse(record);
        } catch (error) {
            return null;
        }
    }

    function folderName(id) {
        const folder = folders.find(candidate => candidate.id === id);
        return folder ? folder.name : KI18n.i18nc("@label folder name", "No folder");
    }

    function folderIcon(id) {
        const folder = folders.find(candidate => candidate.id === id);
        return folder ? (folder.icon || "folder") : "folder";
    }

    function folderColor(id) {
        const folder = folders.find(candidate => candidate.id === id);
        return folder ? (folder.color || "transparent") : "transparent";
    }

    function kindName(kind) {
        const option = kindOptions.find(candidate => candidate.id === kind);
        return option ? option.name : KI18n.i18nc("@label item type", "Unknown type");
    }

    function kindIcon(kind) {
        const option = kindOptions.find(candidate => candidate.id === kind);
        return option ? option.icon : "dialog-warning";
    }

    function relatedEntryFor(entry) {
        if (!entry)
            return null;
        const relatedId = entry.relatedEntryId || "";
        if (relatedId) {
            const related = entries.find(candidate => candidate.id === relatedId);
            if (related)
                return related;
        }
        return entries.find(candidate => candidate.id !== entry.id && candidate.relatedEntryId === entry.id) || null;
    }

    function count(id) {
        return entries.filter(entry => {
            if (id === "trash")
                return entry.trashed;
            if (entry.trashed)
                return false;
            if (id === "all")
                return true;
            if (id === "favorites")
                return entry.favorite;
            return entry.folder === id;
        }).length;
    }

    function selectScope(id) {
        scope = id;
        selectedId = visibleEntries.length ? visibleEntries[0].id : "";
    }

    function navigateToEntry(entry) {
        if (!entry)
            return;
        navigatingToEntry = true;
        scope = entry.trashed ? "trash" : entry.folder || "all";
        query = "";
        selectedId = entry.id;
        navigatingToEntry = false;
    }

    function updateEntry(id, changes) {
        if (Object.prototype.hasOwnProperty.call(changes, "favorite"))
            controller.setFavorite(id, changes.favorite);
        if (Object.prototype.hasOwnProperty.call(changes, "trashed"))
            controller.setTrashed(id, changes.trashed);
        if (Object.prototype.hasOwnProperty.call(changes, "folder"))
            controller.moveEntry(id, changes.folder);
    }

    function saveFolder(id, name, parentId, icon, color) {
        controller.saveFolder(id, name, parentId, icon, color);
    }

    function removeFolder(id, deleteContents) {
        controller.removeFolder(id, deleteContents === true);
    }

    function removeEntry(id) {
        controller.removeEntry(id);
    }

    onSelectedIdChanged: controller.selectEntry(selectedId)
    // Clearing the search returns to the sidebar scope, so the next search starts
    // vault-wide again rather than silently stuck in the last folder.
    onQueryChanged: if (!query.trim())
        searchScope = "all";
    /// A locked vault lists nothing: the scope and selection wait for the unlock.
    function keepSelectionVisible() {
        if (navigatingToEntry || controller.locked)
            return;
        if (!visibleEntries.some(entry => entry.id === selectedId))
            selectedId = visibleEntries.length ? visibleEntries[0].id : "";
    }
    function keepScopeValid() {
        if (controller.locked)
            return;
        if (!["all", "favorites", "trash"].includes(scope) && !folders.some(folder => folder.id === scope))
            selectScope("all");
    }
    onVisibleEntriesChanged: keepSelectionVisible()
    onFoldersChanged: keepScopeValid()

    readonly property Connections controllerConnections: Connections {
        target: store.controller

        function onLockedChanged() {
            store.searchController.poll();
            if (store.controller.locked) {
                store.query = "";
            } else {
                store.keepScopeValid();
                store.keepSelectionVisible();
            }
        }

        function onEntrySaved(id) {
            const saved = store.entries.find(entry => entry.id === id);
            store.scope = saved && saved.folder ? saved.folder : "all";
            store.query = "";
            if (store.selectedId !== id)
                store.selectedId = id;
            else
                store.controller.selectEntry(id);
        }

        function onFolderSaved(id) {
            store.scope = id;
            store.query = "";
        }
    }
}
