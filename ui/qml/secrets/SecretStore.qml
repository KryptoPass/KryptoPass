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
    // The selected item left the list, trashed or moved: nothing takes its place, so a second
    // Delete has no target. `departedIndex` is where it was, for the arrow keys to go on.
    property bool selectionDeparted: false
    property int departedIndex: -1
    property int selectedIndex: -1
    property string listedPlace: ""
    /// `title`, `modified` or `added`.
    property string sortOrder: ["title", "modified"].includes(controller.listOrder()) ? controller.listOrder() : "added"
    /// Z to A, or the newest first.
    property bool sortDescending: controller.listDescending()
    property bool favoritesFirst: controller.listFavoritesFirst()
    /// Today as `dayOf` writes it, kept current while the app stays open past midnight.
    property string today: dayOf(Date.now())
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
    /// The place the list shows: where a search looks while there is one, else `scope`. The
    /// trash is always searched on its own.
    readonly property string listScope: searchMatches && scope !== "trash" ? searchScope : scope
    /// Matches of the current search across every item outside the trash.
    readonly property int matchesEverywhere: searchMatches ? entries.filter(entry => !entry.trashed && !!searchMatches.ids[entry.id]).length : 0
    /// Each entry carries in `section` the group it is listed under, see `sectionTitle`.
    readonly property var visibleEntries: {
        const place = listScope;
        const filtered = entries.filter(entry => {
            if (place === "trash" ? !entry.trashed : entry.trashed)
                return false;
            if (place === "favorites" && !entry.favorite)
                return false;
            if (!["all", "favorites", "trash"].includes(place) && entry.folder !== place)
                return false;
            return !searchMatches || !!searchMatches.ids[entry.id];
        });
        const pinned = favoritesFirst && !["favorites", "trash"].includes(place) && filtered.some(entry => entry.favorite);
        const time = sortOrder === "title" ? "" : sortOrder === "modified" ? "modifiedAt" : "addedAt";
        const direction = sortDescending ? -1 : 1;
        for (const entry of filtered) {
            if (pinned && entry.favorite)
                entry.section = "favorites";
            else if (!time || place === "trash")
                // In the trash a day would read as the day the item was deleted.
                entry.section = pinned ? "others" : "";
            else
                entry.section = entry[time] ? dayOf(entry[time]) : "undated";
        }
        return filtered.sort((left, right) => {
            if (pinned && left.favorite !== right.favorite)
                return left.favorite ? -1 : 1;
            const byTitle = left.title.localeCompare(right.title, undefined, {
                sensitivity: "base",
                numeric: true
            }) || left.id.localeCompare(right.id);
            if (!time)
                return direction * byTitle;
            return direction * ((left[time] || 0) - (right[time] || 0)) || byTitle;
        });
    }

    readonly property Timer dayTimer: Timer {
        interval: 60000
        repeat: true
        running: !store.controller.locked
        triggeredOnStart: true
        onTriggered: store.today = store.dayOf(Date.now())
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

    /// Names start from A and dates from the newest.
    function setSortOrder(order: string) {
        if (order === sortOrder)
            return;
        sortOrder = order;
        sortDescending = order !== "title";
        controller.setListOrder(sortOrder, sortDescending);
    }

    function setSortDescending(descending: bool) {
        if (descending === sortDescending)
            return;
        sortDescending = descending;
        controller.setListOrder(sortOrder, sortDescending);
    }

    function setFavoritesFirst(first: bool) {
        if (first === favoritesFirst)
            return;
        favoritesFirst = first;
        controller.setListFavoritesFirst(first);
    }

    function dayOf(milliseconds: real): string {
        return Qt.formatDate(new Date(milliseconds), "yyyy-MM-dd");
    }

    /// The heading of a `section`: the favorites, the other items or a day.
    function sectionTitle(section: string): string {
        if (section === "favorites")
            return KI18n.i18nc("@title:group items", "Favorites");
        if (section === "others")
            return KI18n.i18nc("@title:group items that are not favorites", "Other Items");
        return dayTitle(section);
    }

    /// A day from `dayOf` as a heading: Today, Yesterday or the date.
    function dayTitle(day: string): string {
        const [year, month, date] = day.split("-").map(Number);
        if (!date)
            return KI18n.i18nc("@title:group items", "No date");
        if (day === today)
            return KI18n.i18nc("@title:group items added today", "Today");
        const [thisYear, thisMonth, thisDate] = today.split("-").map(Number);
        if (day === dayOf(new Date(thisYear, thisMonth - 1, thisDate - 1).getTime()))
            return KI18n.i18nc("@title:group items added yesterday", "Yesterday");
        const format = year === thisYear ? KI18n.i18nc("Qt date format of a day of this year, see QLocale::toString", "dddd, MMMM d") : KI18n.i18nc("Qt date format of a day of another year, see QLocale::toString", "MMMM d, yyyy");
        const title = new Date(year, month - 1, date).toLocaleDateString(Qt.locale(), format);
        return title.charAt(0).toLocaleUpperCase() + title.slice(1);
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

    /// The theme icon of an item without an image.
    function defaultIcon(entry) {
        return entry?.defaultIcon || kindIcon(entry?.kind);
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

    /// Goes to a place; with a search in progress, the search moves there.
    function selectScope(id) {
        searchScope = query.trim() && id !== "trash" ? id : "all";
        scope = id;
        selectedId = visibleEntries.length ? visibleEntries[0].id : "";
    }

    function searchWholeVault() {
        if (scope === "trash")
            scope = "all";
        searchScope = "all";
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

    onSelectedIdChanged: {
        if (selectedId) {
            selectionDeparted = false;
            selectedIndex = visibleEntries.findIndex(entry => entry.id === selectedId);
        }
        controller.selectEntry(selectedId);
    }
    // Clearing the search returns to the sidebar scope, so the next search starts
    // vault-wide again rather than silently stuck in the last folder.
    onQueryChanged: if (!query.trim())
        searchScope = "all"
    /// A locked vault lists nothing: the scope and selection wait for the unlock.
    function keepSelectionVisible() {
        if (navigatingToEntry || controller.locked)
            return;
        const place = listScope + "\n" + query;
        const samePlace = place === listedPlace;
        listedPlace = place;
        if (!samePlace)
            selectionDeparted = false;
        const index = visibleEntries.findIndex(entry => entry.id === selectedId);
        if (index >= 0) {
            selectedIndex = index;
            return;
        }
        if (samePlace && selectedId && entries.length) {
            departedIndex = selectedIndex;
            selectionDeparted = true;
            selectedId = "";
        }
        if (!selectionDeparted)
            selectedId = visibleEntries.length ? visibleEntries[0].id : "";
    }
    /// The item an arrow key goes to after the selected one left, or null.
    function besideDeparted(step) {
        if (!selectionDeparted || selectedId || !visibleEntries.length)
            return null;
        const index = step > 0 ? departedIndex : departedIndex - 1;
        return visibleEntries[Math.max(0, Math.min(index, visibleEntries.length - 1))];
    }
    function keepScopeValid() {
        if (controller.locked)
            return;
        if (!["all", "favorites", "trash"].includes(scope) && !folders.some(folder => folder.id === scope))
            selectScope("all");
        if (!["all", "favorites"].includes(searchScope) && !folders.some(folder => folder.id === searchScope))
            searchScope = "all";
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
