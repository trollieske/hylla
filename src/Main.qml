import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// The window: a sidebar, the section in the middle, the file you are on at the
// right. Everything the keyboard can do is in one place here, so a key never
// means two things depending on where the pointer is.
ApplicationWindow {
    id: win
    width: 1080
    height: 700
    minimumWidth: 640
    minimumHeight: 460
    visible: true
    title: "Hylla"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color muted: Style.secondary
    // Files picked out one at a time with Ctrl, or a run of them with Shift.
    property var picked: ({})
    readonly property bool typing: searchField.activeFocus || pathEditField.activeFocus || win.renameRow >= 0
                                   || connectServerDialog.opened || settingsPopup.opened || commandPalette.opened
                                   || archivePopup.opened || batchRenamePopup.opened || saveWorkspaceDialog.opened
                                   || transferPopup.opened || cloudConnectPopup.opened
                                   || saveSearchDialog.opened || openWithDialog.opened
    readonly property int selectedCount: Object.keys(picked).length
    // Inline rename, split pane, tabs, editable path bar, and drag state.
    property int renameRow: -1
    property bool dragActive: false
    property var dragPaths: []
    property string dragLabel: ""
    property string dragDetail: ""
    property string dragIcon: "documents"
    // The folder or sidebar target the drag is currently over.
    property string dropTargetPath: ""
    property Item dragGhostItem: dragGhost
    // Split pane for side-by-side organizing (Ctrl+Alt+N).
    property bool splitOpen: false
    // Windows Explorer-style inline editable path bar (Ctrl+L).
    property bool pathEditMode: false
    // Browser-style tabs (Ctrl+T / Ctrl+W / Ctrl+Tab). Hidden until 2+ tabs exist.
    property var tabs: []
    property int activeTab: 0
    // The suggestions stay while the search is being written, whether or not
    // the field has the keyboard at that instant.
    property bool searchOpen: false

    // Sentences the search understands, shown while the field is empty. They
    // are translated, because the search reads Norwegian too.
    readonly property var searchSuggestions: [
        qsTr("pdfs from last week"),
        qsTr("screenshots over 2 mb"),
        qsTr("files over 1 gb"),
        qsTr("writing apps"),
        qsTr("from github"),
        qsTr("bilder fra i fjor")
    ]

    function pathIsPicked(path) {
        return win.picked[path] === true;
    }

    function setPickedPaths(paths, additive) {
        let next = additive ? Object.assign({}, win.picked) : ({});
        for (let i = 0; i < paths.length; ++i) {
            if (paths[i] !== "")
                next[paths[i]] = true;
        }
        win.picked = next;
    }

    function toggleRowPicked(row) {
        win.closeSearch();
        const path = backend.pathAt(row);
        if (path === "")
            return;
        let next = Object.assign({}, win.picked);
        // If only a single item was focused via backend.selectedIndex before
        // multi-selecting, include it so toggling another file adds to it.
        if (Object.keys(next).length === 0 && backend.selectedIndex >= 0 && backend.selectedIndex !== row) {
            const cur = backend.pathAt(backend.selectedIndex);
            if (cur !== "")
                next[cur] = true;
        }
        if (next[path]) {
            delete next[path];
            win.picked = next;
            if (backend.selectedIndex === row) {
                const remaining = Object.keys(next);
                backend.select(remaining.length > 0 ? backend.rowForPath(remaining[0]) : -1);
            }
        } else {
            next[path] = true;
            win.picked = next;
            backend.select(row);
        }
    }

    function pickRow(row, modifiers) {
        win.closeSearch();
        const path = backend.pathAt(row);
        if (path === "")
            return;
        if (modifiers & Qt.ControlModifier) {
            win.toggleRowPicked(row);
            return;
        }
        let next = Object.assign({}, win.picked);
        if (modifiers & Qt.ShiftModifier) {
            const anchor = backend.selectedIndex >= 0 ? backend.selectedIndex : row;
            const from = Math.min(anchor, row);
            const to = Math.max(anchor, row);
            for (let i = from; i <= to; ++i) {
                const one = backend.pathAt(i);
                if (one !== "")
                    next[one] = true;
            }
        } else {
            next = {};
            next[path] = true;
        }
        win.picked = next;
        backend.select(row);
    }

    function pickedPaths() {
        const paths = Object.keys(win.picked);
        return paths.length > 0 ? paths : (backend.current.path ? [backend.current.path] : []);
    }

    // Preserves an existing multi-selection when right-clicking one of the
    // picked files; otherwise switches selection to the right-clicked file.
    function openContextMenu(row) {
        const path = backend.pathAt(row);
        if (path !== "" && win.picked[path] !== true) {
            let single = {};
            single[path] = true;
            win.picked = single;
        }
        backend.select(row);
        if (backend.inTrash) {
            trashMenu.row = row;
            trashMenu.popup();
        } else if (backend.current.isApp === true) {
            appMenu.row = row;
            appMenu.popup();
        } else {
            fileMenu.row = row;
            fileMenu.popup();
        }
    }

    function openTransfer(copyMode) {
        const paths = win.pickedPaths();
        if (paths.length === 0)
            return;
        transferDialog.openFor(paths, copyMode === true);
        transferPopup.open();
    }

    // The drag picture: set up where the card is, then follow the pointer
    // while tracking the drop target underneath.
    function beginDrag(label, detail, icon, item, paths) {
        dragPaths = paths || [];
        backend.setDragPaths(dragPaths);
        dragLabel = label;
        dragDetail = detail;
        dragIcon = icon;
        const at = item.mapToItem(null, 0, 0);
        dragGhostItem.x = at.x + 16;
        dragGhostItem.y = at.y + 14;
    }

    // Moves the floating ghost, finds the drop target under the pointer, arms
    // spring-loaded folder opening (650 ms), and seamlessly hands off to a
    // native Wayland OS drag if the pointer crosses the window boundary.
    function updateDrag(x, y) {
        dragActive = true;
        if (x <= 3 || y <= 3 || x >= win.width - 3 || y >= win.height - 3) {
            const out = dragPaths.slice();
            endDrag();
            backend.setDragPaths([]);
            if (out.length > 0)
                backend.startExternalDrag(win, out);
            return;
        }
        dragGhostItem.x = x + 16;
        dragGhostItem.y = y + 14;
        const target = backend.dropTargetAt(win, x, y);
        if (target !== dropTargetPath) {
            dropTargetPath = target;
            if (backend.springLoaded && target.indexOf("/") === 0 && target !== backend.folder && backend.isFolder(target))
                springTimer.restart();
            else
                springTimer.stop();
        }
    }

    function endDrag() {
        springTimer.stop();
        dragActive = false;
        dropTargetPath = "";
        dragPaths = [];
    }

    // Commits an internal drag onto whichever drop target is lit up under the
    // pointer (folder card/row, sidebar favorite, Favorites zone, Trash,
    // Downloads, path bar, tab, split pane, volume, or column). Hold Ctrl to copy.
    function finishDrag(modifiers) {
        springTimer.stop();
        const wasDragging = dragActive;
        const target = dropTargetPath;
        const sources = dragPaths.slice();
        endDrag();
        backend.setDragPaths([]);
        if (!wasDragging || target === "" || sources.length === 0)
            return;
        if (target === ":favorites") {
            backend.pinDropped(sources);
        } else if (target === ":trash") {
            backend.trashPaths(sources);
        } else if (target.indexOf("/") === 0) {
            if (modifiers & Qt.ControlModifier)
                backend.copyPathsTo(sources, target);
            else
                backend.movePaths(sources, target);
        }
    }

    // Spring-loaded folders: hovering a dragged file over a folder for 650 ms
    // opens it automatically while keeping the drag alive. Single-shot, zero idle cost.
    Timer {
        id: springTimer
        interval: 650
        onTriggered: {
            if (!win.dragActive || win.dropTargetPath.indexOf("/") !== 0)
                return;
            const target = win.dropTargetPath;
            if (target !== backend.folder && backend.isFolder(target))
                backend.navigate(target);
        }
    }

    function syncActiveTab() {
        const snap = backend.snapshotState();
        if (tabs.length === 0) {
            tabs = [snap];
            activeTab = 0;
            return;
        }
        let next = tabs.slice();
        next[Math.min(activeTab, next.length - 1)] = snap;
        tabs = next;
    }

    function newTab(folderPath) {
        syncActiveTab();
        let next = tabs.slice();
        const entry = folderPath && folderPath !== ""
            ? { section: "folder", folder: folderPath, query: "", title: backend.fileName(folderPath) || "/" }
            : { section: "home", folder: "", query: "", title: qsTr("Home") };
        next.push(entry);
        tabs = next;
        activeTab = next.length - 1;
        backend.restoreState(entry);
    }

    function switchTab(idx) {
        if (idx < 0 || idx >= tabs.length || idx === activeTab)
            return;
        syncActiveTab();
        activeTab = idx;
        backend.restoreState(tabs[idx]);
    }

    function closeTab(idx) {
        if (tabs.length <= 1 || idx < 0 || idx >= tabs.length)
            return;
        let next = tabs.slice();
        next.splice(idx, 1);
        const nextActive = Math.min(idx <= activeTab ? Math.max(0, activeTab - 1) : activeTab, next.length - 1);
        tabs = next;
        activeTab = nextActive;
        backend.restoreState(tabs[nextActive]);
    }

    function openSplitWith(path) {
        win.splitOpen = true;
        if (path && path !== "")
            splitPane.openFolder(path);
    }

    function openSettings(tabIdx) {
        settingsView.tabIndex = tabIdx !== undefined ? tabIdx : 0;
        settingsView.syncAssistantFields();
        settingsPopup.open();
    }

    function openCloudConnect(providerKey) {
        cloudConnectDialog.openFor(providerKey || "drive");
        cloudConnectPopup.open();
    }

    function openPathEditor() {
        if (backend.view !== "library") {
            backend.setSection("computer");
            return;
        }
        win.pathEditMode = true;
        pathEditField.text = statusBar.activePath !== "" ? statusBar.activePath : backend.homePath;
        pathEditField.forceActiveFocus();
        pathEditField.selectAll();
    }

    function askRename() {
        if (win.selectedCount > 1) {
            win.openBatchRename();
            return;
        }
        if (backend.current.isApp === true || backend.fileCount === 0 || backend.selectedIndex < 0)
            return;
        renameRow = backend.selectedIndex;
    }

    function openArchive(path) {
        if (!path || !backend.isArchive(path))
            return;
        archiveDialog.openArchive(path);
        archivePopup.open();
    }

    function openBatchRename() {
        const paths = win.pickedPaths();
        if (paths.length === 0)
            return;
        batchRenameDialog.load(paths);
        batchRenamePopup.open();
    }

    function applyWorkspace(ws) {
        if (!ws)
            return;
        if (ws.layout)
            backend.setLayout(ws.layout);
        if (ws.tabs && ws.tabs.length > 0) {
            win.tabs = ws.tabs.slice();
            win.activeTab = Math.min(ws.activeTab || 0, win.tabs.length - 1);
            backend.restoreState(win.tabs[win.activeTab]);
        }
        win.splitOpen = ws.splitOpen === true;
        if (win.splitOpen && ws.splitFolder)
            splitPane.openFolder(ws.splitFolder);
    }

    function focusSearch() {
        searchOpen = true;
        searchField.forceActiveFocus();
        searchField.selectAll();
    }

    // Out of the search: no focus kept, nothing waiting for a key press, and
    // the keyboard back in the window so it moves when you change window.
    function closeSearch() {
        if (!searchOpen && !searchField.activeFocus)
            return;
        searchOpen = false;
        searchField.focus = false;
        root.forceActiveFocus();
    }

    Connections {
        target: backend
        function onViewChanged() {
            win.picked = ({});
            win.searchOpen = false;
            win.renameRow = -1;
            win.pathEditMode = false;
            win.syncActiveTab();
        }
        function onNoDefaultApp(path, suffix) {
            openWithDialog.targetPath = path;
            openWithDialog.open();
        }
    }

    // Optional over-the-top Hollywood movie-hacker HUD (off by default, 0% cost).
    HollywoodOverlay {
        anchors.fill: parent
    }

    // The card can't follow the pointer — the grid owns where it is — so this
    // is what the pointer carries, in the window's own coordinates.
    Rectangle {
        id: dragGhost
        objectName: "dragGhost"
        visible: win.dragActive
        z: 1000
        width: Math.min(268, dragText.implicitWidth + 74)
        height: 46
        radius: Style.controlRadius
        color: theme.background
        border.width: 1.5
        border.color: win.dropTargetPath === ":trash" ? Style.danger : theme.accent
        opacity: 0.96

        RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: Style.smallRadius
                color: win.dropTargetPath === ":trash" ? Style.dangerSoft : Style.accentSoft

                Glyph {
                    anchors.centerIn: parent
                    name: win.dropTargetPath === ":trash" ? "trash" : win.dragIcon
                    size: 16
                    color: win.dropTargetPath === ":trash" ? Style.danger : theme.accent
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    id: dragText
                    Layout.fillWidth: true
                    text: win.dragLabel
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideMiddle
                }
                Text {
                    Layout.fillWidth: true
                    text: win.dropTargetPath === ":favorites" ? qsTr("Pin to Favorites")
                        : win.dropTargetPath === ":trash" ? qsTr("Move to the trash")
                        : win.dropTargetPath !== "" ? qsTr("Move to %1").arg(backend.fileName(win.dropTargetPath) || win.dropTargetPath)
                        : win.dragDetail
                    font.pixelSize: 9
                    color: win.dropTargetPath !== "" ? (win.dropTargetPath === ":trash" ? Style.danger : theme.accent) : Style.muted
                    elide: Text.ElideRight
                }
            }
        }
    }

    // A click on anything that isn't a control leaves the search, so the
    // field never sits waiting for keys you meant for somewhere else.
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: win.closeSearch()
    }

    onActiveChanged: {
        if (!win.active) {
            win.closeSearch();
            if (win.dragActive) {
                win.endDrag();
                backend.setDragPaths([]);
            }
        } else if (!win.typing) {
            root.forceActiveFocus();
        }
    }

    RowLayout {
        id: root
        anchors.fill: parent
        spacing: 0
        focus: true
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        Sidebar {
            Layout.preferredWidth: 236
            Layout.fillHeight: true
            onChosen: section => {
                win.closeSearch();
                backend.setSection(section);
            }
            onOpenInTab: path => win.newTab(path)
            onOpenInSplit: path => win.openSplitWith(path)
            onConnectServerAsked: connectServerDialog.open()
            onOpenSettingsAsked: tab => win.openSettings(tab)
            onWorkspaceChosen: ws => win.applyWorkspace(ws)
        }

        // Everything above the section: unified macOS-style toolbar and views.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 56

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 10

            // Back / Forward navigation pair, Finder-style.
            Row {
                spacing: 2
                visible: backend.canGoBack || backend.canGoForward || backend.view !== "home"

                Rectangle {
                    width: 28
                    height: 28
                    radius: Style.smallRadius
                    color: hoverBack.hovered && (backend.canGoBack || backend.view !== "home") ? Style.hover : "transparent"
                    opacity: backend.canGoBack || backend.view !== "home" ? 1 : 0.35
                    Glyph {
                        anchors.centerIn: parent
                        name: "back"
                        size: 16
                        color: theme.foreground
                    }
                    HoverHandler { id: hoverBack }
                    MouseArea {
                        anchors.fill: parent
                        enabled: backend.canGoBack || backend.view !== "home"
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.goBack()
                    }
                }

                Rectangle {
                    width: 28
                    height: 28
                    radius: Style.smallRadius
                    visible: backend.section === "folder" || backend.canGoForward
                    color: hoverForward.hovered && backend.canGoForward ? Style.hover : "transparent"
                    opacity: backend.canGoForward ? 1 : 0.32
                    Glyph {
                        anchors.centerIn: parent
                        name: "forward"
                        size: 16
                        color: theme.foreground
                    }
                    HoverHandler { id: hoverForward }
                    MouseArea {
                        anchors.fill: parent
                        enabled: backend.canGoForward
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.goForward()
                    }
                }
            }

            ColumnLayout {
                id: heading
                spacing: 1
                Layout.preferredWidth: Math.min(Math.max(heading.implicitWidth, 110), win.width * 0.34)
                Layout.maximumWidth: 440

                Text {
                    Layout.fillWidth: true
                    text: backend.title !== "" ? backend.title : qsTr("My Computer")
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: win.selectedCount > 1
                          ? qsTr("%n selected", "", win.selectedCount) + " · " + backend.sizeForPaths(Object.keys(win.picked))
                          : backend.subtitle
                    font.pixelSize: 11
                    color: win.selectedCount > 1 ? theme.accent : win.muted
                    elide: Text.ElideMiddle
                    visible: text !== ""
                }
            }

            Item { Layout.fillWidth: true }

            // Unified search pill.
            Rectangle {
                id: searchBox
                Layout.preferredWidth: Math.max(150, Math.min(340, win.width * 0.27))
                Layout.preferredHeight: 32
                radius: Style.controlRadius
                color: searchField.activeFocus ? Style.selection
                     : hoverSearch.hovered ? Style.controlHover : Style.control
                border.width: 1
                border.color: searchField.activeFocus ? theme.accent : Style.border
                Behavior on border.color { ColorAnimation { duration: 120 } }
                Behavior on color { ColorAnimation { duration: 110 } }

                Glyph {
                    id: searchGlyph
                    name: "search"
                    size: 14
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    color: searchField.activeFocus ? theme.accent : win.muted
                }

                TextField {
                    id: searchField
                    objectName: "searchField"
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 7
                    anchors.right: sparkleGlyph.visible ? sparkleGlyph.left : (clearGlyph.visible ? clearGlyph.left : keyHint.left)
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.foreground
                    font.pixelSize: 12
                    background: Item {}
                    padding: 0
                    selectByMouse: true
                    onTextEdited: backend.setQuery(text)
                    onAccepted: backend.setQuery(text)
                    Keys.onEscapePressed: {
                        backend.clearQuery();
                        win.searchOpen = false;
                    }
                    Connections {
                        target: backend
                        function onQueryChanged() {
                            if (searchField.text !== backend.query)
                                searchField.text = backend.query;
                        }
                    }
                }

                Text {
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 7
                    anchors.right: keyHint.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Search files and folders")
                    font.pixelSize: 12
                    color: win.muted
                    elide: Text.ElideRight
                    visible: searchField.text === "" && !searchField.activeFocus
                }

                // Subtle keycap hint when empty and unfocused.
                Rectangle {
                    id: keyHint
                    anchors.right: sparkleGlyph.visible ? sparkleGlyph.left : parent.right
                    anchors.rightMargin: sparkleGlyph.visible ? 6 : 9
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 4
                    visible: searchField.text === "" && !searchField.activeFocus
                    color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.06)
                    border.width: 1
                    border.color: Style.hairline

                    Text {
                        anchors.centerIn: parent
                        text: "/"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: Style.muted
                    }
                }

                // Only shown when the user explicitly opts into Smart Search AI in Settings.
                Glyph {
                    id: sparkleGlyph
                    name: "sparkle"
                    size: 13
                    visible: assistant.enabled
                    anchors.right: clearGlyph.visible ? clearGlyph.left : parent.right
                    anchors.rightMargin: clearGlyph.visible ? 6 : 9
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (backend.query !== "")
                                assistant.interpret(backend.query);
                            else
                                win.openSettings(2);
                        }
                    }
                }

                Glyph {
                    id: clearGlyph
                    name: "close"
                    size: 13
                    anchors.right: parent.right
                    anchors.rightMargin: 9
                    anchors.verticalCenter: parent.verticalCenter
                    color: win.muted
                    visible: searchField.text !== ""
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.clearQuery();
                            searchField.forceActiveFocus();
                        }
                    }
                }

                HoverHandler { id: hoverSearch }
                MouseArea {
                    anchors.fill: parent
                    onClicked: searchField.forceActiveFocus()
                }
            }

            // Segmented view control with smoothly gliding active indicator.
            Rectangle {
                id: viewSeg
                Layout.preferredHeight: 32
                Layout.preferredWidth: 100
                radius: Style.controlRadius
                color: Style.control
                border.width: 1
                border.color: Style.border

                readonly property int activeIndex: backend.layout === "grid" ? 0 : backend.layout === "list" ? 1 : 2

                // Gliding pill behind the active mode (event-driven, zero idle cost).
                Rectangle {
                    x: 3 + viewSeg.activeIndex * 32
                    y: 3
                    width: 30
                    height: 26
                    radius: Style.smallRadius
                    color: Style.selection
                    border.width: 1
                    border.color: Style.topHighlight
                    Behavior on x { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                }

                Row {
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [
                            { key: "grid", icon: "grid", tip: qsTr("Grid") + " (Ctrl+1)" },
                            { key: "list", icon: "list", tip: qsTr("List") + " (Ctrl+2)" },
                            { key: "columns", icon: "columns", tip: qsTr("Columns") + " (Ctrl+3)" }
                        ]

                        delegate: Rectangle {
                            id: seg
                            required property var modelData
                            width: 30
                            height: 26
                            radius: Style.smallRadius
                            color: backend.layout !== modelData.key && segHover.hovered ? Style.hover : "transparent"
                            Behavior on color { ColorAnimation { duration: 90 } }

                            Glyph {
                                anchors.centerIn: parent
                                name: modelData.icon
                                size: 14
                                color: backend.layout === modelData.key ? theme.accent : win.muted
                                Behavior on color { ColorAnimation { duration: 130 } }
                            }
                            ToolTip.visible: segHover.hovered
                            ToolTip.text: modelData.tip
                            ToolTip.delay: 500
                            HoverHandler { id: segHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.setLayout(modelData.key)
                            }
                        }
                    }
                }
            }

            // Sort dropdown button.
            Rectangle {
                id: sortButton
                Layout.preferredHeight: 32
                Layout.preferredWidth: win.width < 1100 ? 32 : sortLabel.implicitWidth + 40
                radius: Style.controlRadius
                color: hoverSort.hovered ? Style.controlHover : Style.control
                border.width: 1
                border.color: Style.border
                Behavior on color { ColorAnimation { duration: 100 } }

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Glyph {
                        name: "sort"
                        size: 14
                        anchors.verticalCenter: parent.verticalCenter
                        color: win.muted
                    }
                    Text {
                        id: sortLabel
                        anchors.verticalCenter: parent.verticalCenter
                        visible: win.width >= 1100
                        text: backend.sortLabel
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: theme.foreground
                    }
                }
                HoverHandler { id: hoverSort }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sortMenu.popup()
                }
            }

            // Split-pane toggle button (Ctrl+Alt+N).
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: 32
                radius: Style.controlRadius
                color: win.splitOpen ? Style.selection
                     : hoverSplit.hovered ? Style.controlHover : Style.control
                border.width: 1
                border.color: win.splitOpen ? Style.accentHairline : Style.border
                Behavior on color { ColorAnimation { duration: 100 } }

                Glyph {
                    anchors.centerIn: parent
                    name: "split"
                    size: 15
                    color: win.splitOpen ? theme.accent : win.muted
                }
                ToolTip.visible: hoverSplit.hovered
                ToolTip.text: qsTr("Split pane") + " (Ctrl+Alt+N)"
                ToolTip.delay: 500
                HoverHandler { id: hoverSplit }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.splitOpen = !win.splitOpen
                }
            }

            // Inspector toggle button.
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: 32
                radius: Style.controlRadius
                color: backend.inspector ? Style.selection
                     : hoverInspector.hovered ? Style.controlHover : Style.control
                border.width: 1
                border.color: backend.inspector ? Style.accentHairline : Style.border
                Behavior on color { ColorAnimation { duration: 100 } }

                Glyph {
                    anchors.centerIn: parent
                    name: "info"
                    size: 15
                    color: backend.inspector ? theme.accent : win.muted
                }
                ToolTip.visible: hoverInspector.hovered
                ToolTip.text: qsTr("Inspector") + " (I)"
                ToolTip.delay: 500
                HoverHandler { id: hoverInspector }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.toggleInspector()
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Style.hairline
        }
        }

        // Sleek tab strip (Ctrl+T / Ctrl+W): stays completely invisible when
        // only 1 tab is open so the single-tab workspace stays calm.
        Rectangle {
            id: tabStrip
            Layout.fillWidth: true
            Layout.preferredHeight: win.tabs.length > 1 ? 34 : 0
            visible: win.tabs.length > 1
            color: Style.sunken

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 4

                Repeater {
                    model: win.tabs

                    delegate: Rectangle {
                        id: tabItem
                        required property var modelData
                        required property int index

                        readonly property bool isCurrent: tabItem.index === win.activeTab
                        readonly property string dropPath: tabItem.modelData.section === "folder" ? (tabItem.modelData.folder || "") : ""
                        readonly property bool isDropTarget: dropPath !== "" && win.dropTargetPath === dropPath

                        Layout.fillWidth: true
                        Layout.maximumWidth: 220
                        Layout.preferredHeight: 26
                        radius: Style.smallRadius
                        color: tabItem.isDropTarget ? Style.dropFill
                             : tabItem.isCurrent ? Style.selection
                             : tabHover.hovered ? Style.hover : "transparent"
                        border.width: tabItem.isDropTarget ? 1.5 : (tabItem.isCurrent ? 1 : 0)
                        border.color: tabItem.isDropTarget ? theme.accent : Style.border
                        Behavior on color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 6
                            spacing: 6

                            Glyph {
                                name: tabItem.modelData.section === "folder" ? "folder"
                                    : tabItem.modelData.section === "home" ? "home" : "columns"
                                size: 12
                                color: tabItem.isCurrent || tabItem.isDropTarget ? theme.accent : Style.muted
                            }
                            Text {
                                Layout.fillWidth: true
                                text: tabItem.modelData.title || qsTr("Home")
                                font.pixelSize: 11
                                font.weight: tabItem.isCurrent ? Font.DemiBold : Font.Normal
                                color: tabItem.isCurrent ? theme.foreground : Style.secondary
                                elide: Text.ElideMiddle
                            }
                            Rectangle {
                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                radius: 4
                                color: closeTabHover.hovered ? Style.hover : "transparent"
                                opacity: tabHover.hovered || tabItem.isCurrent ? 0.85 : 0

                                Glyph {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 10
                                    color: Style.muted
                                }
                                HoverHandler { id: closeTabHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.closeTab(tabItem.index)
                                }
                            }
                        }

                        HoverHandler { id: tabHover }
                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: 24
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.MiddleButton)
                                    win.closeTab(tabItem.index);
                                else
                                    win.switchTab(tabItem.index);
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Style.smallRadius
                    color: addTabHover.hovered ? Style.hover : "transparent"

                    Glyph {
                        anchors.centerIn: parent
                        name: "add"
                        size: 13
                        color: Style.secondary
                    }
                    HoverHandler { id: addTabHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: win.newTab("")
                    }
                }

                Item { Layout.fillWidth: true }
            }

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Style.hairline
            }
        }

        // With the field empty, a few ways to ask for something: real
        // sentences this search understands, so nobody has to guess.
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: win.searchOpen && searchField.text === "" && backend.query === "" ? 10 : 0
            Layout.preferredHeight: win.searchOpen && searchField.text === "" && backend.query === "" ? 32 : 0
            spacing: 6
            visible: Layout.preferredHeight > 0

            Repeater {
                model: searchSuggestions

                delegate: Rectangle {
                    required property string modelData
                    height: 24
                    width: suggestionText.implicitWidth + 20
                    radius: Style.chipRadius
                    color: suggestionHover.containsMouse ? Style.hover : "transparent"
                    border.width: 1
                    border.color: Style.hairline

                    Text {
                        id: suggestionText
                        anchors.centerIn: parent
                        text: modelData
                        font.pixelSize: 10 < 11 ? 11 : 11
                        color: Style.secondary
                    }
                    MouseArea {
                        id: suggestionHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setQuery(modelData)
                    }
                }
            }
        }

        // In a folder, the search either stays in it or goes through
        // everything; the switch says which and is always in sight.
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: backend.section === "folder" ? 8 : 0
            Layout.preferredHeight: backend.section === "folder" ? 28 : 0
            spacing: 6
            visible: backend.section === "folder"

            Repeater {
                model: [
                    { everywhere: false, label: qsTr("This folder") },
                    { everywhere: true, label: qsTr("Everywhere") }
                ]

                delegate: Rectangle {
                    required property var modelData
                    height: 24
                    width: scopeText.implicitWidth + 20
                    radius: Style.chipRadius
                    color: backend.searchEverywhere === modelData.everywhere
                           ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.20) : "transparent"
                    border.width: 1
                    border.color: backend.searchEverywhere === modelData.everywhere
                                  ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45) : Style.hairline

                    Text {
                        id: scopeText
                        anchors.centerIn: parent
                        text: modelData.label
                        font.pixelSize: 10
                        color: backend.searchEverywhere === modelData.everywhere ? theme.foreground : Style.secondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setSearchEverywhere(modelData.everywhere)
                    }
                }
            }
        }

        // What the search understood, as chips you can take back out.
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: backend.chips.length > 0 ? 8 : 0
            Layout.preferredHeight: backend.chips.length > 0 ? 34 : 0
            spacing: 6
            visible: backend.chips.length > 0

            Repeater {
                model: backend.chips

                delegate: Rectangle {
                    id: chip
                    required property int index
                    required property var modelData
                    width: chipRow.implicitWidth + 18
                    height: 26
                    radius: 13
                    color: chip.modelData.kind === "not" ? "transparent"
                         : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                    border.width: 1
                    border.color: chip.modelData.kind === "not" ? Style.secondary
                                : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.4)
                    // An exclusion is drawn as one, not only coloured as one.
                    Rectangle {
                        visible: chip.modelData.kind === "not"
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: Style.secondary
                        opacity: 0.35
                    }

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.label
                            font.pixelSize: 11
                            color: theme.foreground
                        }
                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "close"
                            size: 10
                            color: win.muted
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -5
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    backend.removeChip(chip.index);
                                    searchField.forceActiveFocus();
                                }
                            }
                        }
                    }
                }
            }
        }

        // The section itself, and the file you are on beside it.
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 0

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // In the trash, the two things you can do are said out loud.
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: backend.inTrash ? 48 : 0
                        visible: backend.inTrash
                        color: Style.panel

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 24
                            anchors.rightMargin: 20
                            spacing: 10

                            Glyph {
                                name: "trash"
                                size: 16
                                color: theme.colors.red || theme.accent
                            }
                            Text {
                                text: qsTr("Everything here was moved to the trash. Nothing is gone for good yet.")
                                font.pixelSize: 11
                                color: Style.secondary
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Button {
                                text: qsTr("Put back")
                                font.pixelSize: 11
                                Material.roundedScale: theme.radius
                                focusPolicy: Qt.NoFocus
                                enabled: backend.fileCount > 0
                                onClicked: backend.restorePaths(win.pickedPaths())
                            }
                            Button {
                                id: emptyTrashButton
                                text: qsTr("Empty the trash")
                                font.pixelSize: 11
                                highlighted: true
                                Material.roundedScale: theme.radius
                                focusPolicy: Qt.NoFocus
                                onClicked: backend.emptyTrash()
                                contentItem: Text {
                                    text: emptyTrashButton.text
                                    font: emptyTrashButton.font
                                    color: theme.accentForeground
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                    }

                    StackLayout {
                        id: pages
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        currentIndex: backend.view === "home" ? 0
                                    : backend.view === "duplicates" ? 2
                                    : backend.view === "cleanup" ? 3
                                    : backend.view === "storage" ? 4
                                    : backend.view === "computer" ? 5 : 1

                        // A section arrives with a short fade rather than a cut.
                        onCurrentIndexChanged: pageFade.restart()
                        SequentialAnimation {
                            id: pageFade
                            NumberAnimation { target: pages; property: "opacity"; from: 0.35; to: 1; duration: 150; easing.type: Easing.OutCubic }
                        }

                        // My Computer (unified Home + Volumes + Storage)
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            HomeView {
                                objectName: "homeView"
                                anchors.fill: parent
                                onContext: place => {
                                    placeMenu.place = place;
                                    placeMenu.popup();
                                }
                                onConnectServerAsked: connectServerDialog.open()
                                onAddCloudAsked: provider => win.openCloudConnect(provider)
                                onOpenSettingsAsked: tab => win.openSettings(tab)
                            }
                        }

                        // A section
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // Columns view works in both folders and shelves/search.
                            MillerView {
                                id: millerView
                                objectName: "millerView"
                                anchors.fill: parent
                                visible: backend.layout === "columns"
                                onBackgroundContext: backgroundMenu.popup()
                            }

                            FilesView {
                                id: filesView
                                objectName: "filesView"
                                anchors.fill: parent
                                visible: backend.layout !== "columns"
                                picked: win.picked
                                onActivate: row => {
                                    const p = backend.pathAt(row);
                                    if (backend.isArchive(p))
                                        win.openArchive(p);
                                    else
                                        backend.open(row);
                                }
                                onPick: (row, modifiers) => win.pickRow(row, modifiers)
                                onContext: row => win.openContextMenu(row)
                                onBackgroundContext: backgroundMenu.popup()
                            }
                        }

                        // Duplicates
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            DuplicatesView {
                                anchors.fill: parent
                            }
                        }

                        // Clean Up
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            CleanupView {
                                anchors.fill: parent
                            }
                        }

                        // Storage
                        Item {
                            objectName: "storageView"
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            StorageView {
                                id: storageView
                                anchors.fill: parent
                                picked: win.picked
                                onActivate: row => backend.open(row)
                                onPick: (row, modifiers) => win.pickRow(row, modifiers)
                                onContext: row => win.openContextMenu(row)
                            }
                        }

                        // Computer
                        Item {
                            objectName: "computerView"
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ComputerView {
                                anchors.fill: parent
                                onContext: place => {
                                    placeMenu.place = place;
                                    placeMenu.popup();
                                }
                                onConnectServerAsked: connectServerDialog.open()
                            }
                        }
                    }
                }
            }

            SplitPane {
                id: splitPane
                objectName: "splitPane"
                Layout.preferredWidth: Math.min(340, Math.max(240, Math.floor(win.width * 0.28)))
                Layout.fillHeight: true
                visible: win.splitOpen
                onCloseAsked: win.splitOpen = false
            }

            Inspector {
                objectName: "inspector"
                Layout.preferredWidth: 296
                Layout.fillHeight: true
                visible: backend.inspector && backend.view === "library" && backend.fileCount > 0 && backend.selectedIndex >= 0
                         && win.width >= (win.splitOpen ? 1380 : backend.layout === "columns" ? 1060 : 820)
                onQuickLookAsked: quickLook.open()
                onBrowseArchiveAsked: path => win.openArchive(path)
                onTransferAsked: win.openTransfer(false)
            }
        }

            // Floating multi-select action capsule: glides up when 2+ files are
            // picked so batch Copy, Compress or Trash is one click away.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: win.selectedCount > 1 && backend.view === "library" ? 46 : 0
                visible: Layout.preferredHeight > 0

                Rectangle {
                    anchors.centerIn: parent
                    height: 36
                    width: multiRow.implicitWidth + 20
                    radius: Style.chipRadius
                    color: Style.panel
                    border.width: 1
                    border.color: Style.accentHairline

                    Row {
                        id: multiRow
                        anchors.centerIn: parent
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: qsTr("%n selected", "", win.selectedCount) + " · " + backend.sizeForPaths(Object.keys(win.picked))
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: theme.accent
                        }
                        Rectangle {
                            width: 1; height: 14; color: Style.hairline; anchors.verticalCenter: parent.verticalCenter
                        }
                        Rectangle {
                            height: 24; width: mtrText.implicitWidth + 14; radius: Style.chipRadius
                            color: mtrHover.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent
                            anchors.verticalCenter: parent.verticalCenter
                            Text { id: mtrText; anchors.centerIn: parent; text: qsTr("Transfer…"); font.pixelSize: 11; font.weight: Font.DemiBold; color: theme.accentForeground }
                            MouseArea { id: mtrHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.openTransfer(false) }
                        }
                        Rectangle {
                            height: 24; width: mcText.implicitWidth + 14; radius: Style.chipRadius
                            color: mcHover.containsMouse ? Style.controlHover : Style.control
                            anchors.verticalCenter: parent.verticalCenter
                            Text { id: mcText; anchors.centerIn: parent; text: qsTr("Copy"); font.pixelSize: 11; color: theme.foreground }
                            MouseArea { id: mcHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.copyToClipboard(win.pickedPaths()) }
                        }
                        Rectangle {
                            height: 24; width: mrText.implicitWidth + 14; radius: Style.chipRadius
                            color: mrHover.containsMouse ? Style.controlHover : Style.control
                            anchors.verticalCenter: parent.verticalCenter
                            Text { id: mrText; anchors.centerIn: parent; text: qsTr("Rename"); font.pixelSize: 11; color: theme.foreground }
                            MouseArea { id: mrHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.openBatchRename() }
                        }
                        Rectangle {
                            height: 24; width: mzText.implicitWidth + 14; radius: Style.chipRadius
                            color: mzHover.containsMouse ? Style.controlHover : Style.control
                            anchors.verticalCenter: parent.verticalCenter
                            Text { id: mzText; anchors.centerIn: parent; text: qsTr("Compress"); font.pixelSize: 11; color: theme.foreground }
                            MouseArea { id: mzHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.compressPaths(win.pickedPaths()) }
                        }
                        Rectangle {
                            height: 24; width: mtText.implicitWidth + 14; radius: Style.chipRadius
                            color: mtHover.containsMouse ? Style.dangerSoft : Style.control
                            anchors.verticalCenter: parent.verticalCenter
                            Text { id: mtText; anchors.centerIn: parent; text: qsTr("Trash"); font.pixelSize: 11; color: mtHover.containsMouse ? Style.danger : theme.foreground }
                            MouseArea { id: mtHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.trashPaths(win.pickedPaths()) }
                        }
                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "close"
                            size: 12
                            color: Style.muted
                            MouseArea { anchors.fill: parent; anchors.margins: -6; cursorShape: Qt.PointingHandCursor; onClicked: win.picked = ({}) }
                        }
                    }
                }
            }

            // macOS Finder Path Bar + Windows Explorer inline editable address
            // bar (Ctrl+L) + Status Bar.
            Rectangle {
                id: statusBar
                Layout.fillWidth: true
                Layout.preferredHeight: backend.view === "library" && backend.showPathBar ? 32 : 0
                visible: backend.view === "library" && backend.showPathBar
                color: Style.sunken

                readonly property string activePath: backend.section === "folder" && backend.folder !== ""
                    ? backend.folder
                    : ((backend.current && backend.current.folder) ? String(backend.current.folder) : "")
                readonly property var pathCrumbs: backend.pathBreadcrumbs(activePath)

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Style.hairline
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 16
                    spacing: 6

                    // Inline editable path input (Ctrl+L or click edit icon).
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        visible: win.pathEditMode
                        radius: Style.smallRadius
                        color: Style.selection
                        border.width: 1
                        border.color: theme.accent

                        TextField {
                            id: pathEditField
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            font.pixelSize: 11
                            color: theme.foreground
                            background: Item {}
                            padding: 0
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            onAccepted: {
                                const entered = text.trim();
                                win.pathEditMode = false;
                                root.forceActiveFocus();
                                if (entered !== "")
                                    backend.goToPath(entered);
                            }
                            Keys.onEscapePressed: {
                                win.pathEditMode = false;
                                root.forceActiveFocus();
                            }
                        }
                    }

                    Row {
                        id: pathTrail
                        spacing: 2
                        visible: !win.pathEditMode && statusBar.pathCrumbs.length > 0

                        Repeater {
                            model: statusBar.pathCrumbs

                            delegate: Item {
                                id: pCrumb
                                required property int index
                                required property var modelData

                                readonly property string dropPath: pCrumb.modelData.path
                                readonly property bool isDrop: win.dropTargetPath === pCrumb.dropPath || pDrop.containsDrag

                                width: pRow.implicitWidth + 10
                                height: 22
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: pCrumb.isDrop ? Style.dropFill
                                         : pHover.hovered ? Style.hover : "transparent"
                                    border.width: pCrumb.isDrop ? 1 : 0
                                    border.color: theme.accent
                                }

                                Row {
                                    id: pRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Glyph {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: pCrumb.modelData.icon || "folder"
                                        size: 11
                                        color: pCrumb.isDrop || pCrumb.modelData.icon === "cloud" ? theme.accent : Style.muted
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: pCrumb.modelData.label
                                        font.pixelSize: 11
                                        font.weight: pCrumb.index === statusBar.pathCrumbs.length - 1 ? Font.Medium : Font.Normal
                                        color: pCrumb.isDrop || pHover.hovered ? theme.accent
                                             : pCrumb.index === statusBar.pathCrumbs.length - 1 ? theme.foreground : Style.secondary
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: pCrumb.index < statusBar.pathCrumbs.length - 1
                                        text: "›"
                                        font.pixelSize: 11
                                        color: Style.muted
                                        opacity: 0.6
                                    }
                                }

                                HoverHandler { id: pHover }
                                DropArea {
                                    id: pDrop
                                    anchors.fill: parent
                                    onEntered: drag => {
                                        drag.accept(Qt.MoveAction);
                                        win.dropTargetPath = pCrumb.dropPath;
                                    }
                                    onExited: if (win.dropTargetPath === pCrumb.dropPath)
                                        win.dropTargetPath = "";
                                    onDropped: drop => {
                                        const sources = backend.dropSources(drop.urls);
                                        if (sources.length > 0)
                                            backend.movePaths(sources, pCrumb.dropPath);
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.navigate(pCrumb.dropPath)
                                }
                            }
                        }
                    }

                    // Edit path button (Windows Explorer address bar style).
                    Rectangle {
                        visible: !win.pathEditMode
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        radius: 5
                        color: editPathHover.hovered ? Style.hover : "transparent"

                        Glyph {
                            anchors.centerIn: parent
                            name: "edit"
                            size: 11
                            color: editPathHover.hovered ? theme.accent : Style.muted
                            opacity: editPathHover.hovered ? 1 : 0.65
                        }
                        ToolTip.visible: editPathHover.hovered
                        ToolTip.text: qsTr("Type a path") + " (Ctrl+L)"
                        ToolTip.delay: 450
                        HoverHandler { id: editPathHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.openPathEditor()
                        }
                    }

                    Item {
                        visible: !win.pathEditMode
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        MouseArea {
                            anchors.fill: parent
                            onDoubleClicked: win.openPathEditor()
                        }
                    }

                    Text {
                        visible: !win.pathEditMode
                        text: win.selectedCount > 1
                              ? qsTr("%n selected", "", win.selectedCount) + " · " + backend.sizeForPaths(Object.keys(win.picked))
                              : qsTr("%n items", "", backend.fileCount) + " · " + backend.sizeText(backend.diskFree) + " " + qsTr("free")
                        font.pixelSize: 10
                        font.weight: win.selectedCount > 1 ? Font.DemiBold : Font.Normal
                        color: win.selectedCount > 1 ? theme.accent : Style.muted
                    }
                }
            }

            // A copy or a move of any size says how far it has come, and can
            // be stopped.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: backend.taskRunning ? 40 : 0
                visible: backend.taskRunning
                color: Style.panel

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 16
                    spacing: 12

                    Text {
                        text: backend.taskLabel
                        font.pixelSize: 11
                        color: theme.foreground
                        Layout.preferredWidth: 180
                        elide: Text.ElideRight
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6

                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.12)
                        }
                        Rectangle {
                            height: parent.height
                            radius: 3
                            width: Math.max(2, parent.width * backend.taskProgress / 100)
                            color: theme.accent
                            Behavior on width { NumberAnimation { duration: 140 } }
                        }
                    }

                    Text {
                        text: backend.taskProgress + "%"
                        font.pixelSize: 11
                        color: Style.secondary
                        Layout.preferredWidth: 40
                        horizontalAlignment: Text.AlignRight
                    }

                    Text {
                        text: qsTr("Stop")
                        font.pixelSize: 11
                        color: theme.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.cancelTask()
                        }
                    }
                }
            }

            // A song plays in the window, not in a program of its own.
            Player {
                Layout.fillWidth: true
                Layout.preferredHeight: backend.playingPath !== "" ? 52 : 0
                visible: backend.playingPath !== ""
            }
        }
    }

    // ------------------------------------------------------------ overlays

    Popup {
        id: quickLook
        objectName: "quickLook"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(win.width - 80, 1040)
        height: Math.min(win.height - 80, 760)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Style.radius
        }

        QuickLook {
            anchors.fill: parent
            file: backend.current
            onClose: quickLook.close()
        }
    }

    Popup {
        id: welcomePopup
        objectName: "welcome"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        visible: backend.welcome
        background: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }

        WelcomeView {
            anchors.fill: parent
            onStart: backend.dismissWelcome()
        }
    }

    Popup {
        id: help
        objectName: "help"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(720, win.width - 80)
        padding: 24
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Style.radius
        }

        ColumnLayout {
            spacing: 14
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Text {
                text: qsTr("Shortcuts")
                font.pixelSize: 16
                font.weight: Font.DemiBold
                color: theme.foreground
                Layout.bottomMargin: 4
            }

            // The welcome is worth seeing twice, if only to show someone else.
            Text {
                text: qsTr("Show the welcome again")
                font.pixelSize: 11
                color: theme.accent
                Layout.topMargin: 4
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        help.close();
                        backend.showWelcome();
                    }
                }
            }

            Repeater {
                model: [
                    { keys: "↑ ↓ ← →", action: qsTr("Move through the shelf") },
                    { keys: "Space", action: qsTr("Quick look at the file") },
                    { keys: "Return", action: qsTr("Open it") },
                    { keys: "Shift+Return", action: qsTr("Show it in its folder") },
                    { keys: "Delete", action: qsTr("Move it to the trash") },
                    { keys: "Ctrl+C / Ctrl+X", action: qsTr("Copy or cut what is picked") },
                    { keys: "Ctrl+V", action: qsTr("Paste into this folder") },
                    { keys: "Ctrl+Z", action: qsTr("Undo the last thing done to a file") },
                    { keys: "F5", action: qsTr("Read the folder again") },
                    { keys: "Ctrl+Shift+N", action: qsTr("New folder") },
                    { keys: "F2", action: qsTr("Rename") },
                    { keys: "Shift+F10", action: qsTr("The menu for the selection") },
                    { keys: "Ctrl+Alt+T", action: qsTr("Open a terminal here") },
                    { keys: "Ctrl+D", action: qsTr("Save this search") },
                    { keys: "Ctrl+,", action: qsTr("Smart search settings") },
                    { keys: "/", action: qsTr("Search, as you would say it") },
                    { keys: "Ctrl+A", action: qsTr("Pick every file in the section") },
                    { keys: "G / L", action: qsTr("Grid or list") },
                    { keys: "Ctrl+1 / 2 / 3", action: qsTr("Grid, list or columns") },
                    { keys: "Ctrl+T / Ctrl+W", action: qsTr("New tab or close tab") },
                    { keys: "Ctrl+Alt+N", action: qsTr("Toggle split pane") },
                    { keys: "Ctrl+L", action: qsTr("Type a path") },
                    { keys: "Ctrl+K", action: qsTr("Connect to server…") },
                    { keys: "Ctrl+Shift+P", action: qsTr("Command palette") },
                    { keys: "Ctrl+Shift+H", action: qsTr("Toggle Hollywood Mode") },
                    { keys: "Ctrl+P", action: qsTr("Pin this folder") },
                    { keys: "V", action: qsTr("Next view: grid, list, columns") },
                    { keys: "+ / −", action: qsTr("Bigger or smaller cards") },
                    { keys: "S", action: qsTr("Change what it is sorted by") },
                    { keys: "I", action: qsTr("Show or hide the inspector") },
                    { keys: "Backspace", action: qsTr("Go back") },
                    { keys: "Alt+Up", action: qsTr("The folder above") },
                    { keys: "Ctrl+Right", action: qsTr("Forward again") },
                    { keys: "H", action: qsTr("Home") },
                    { keys: "1 … 6", action: qsTr("Images through Apps") },
                    { keys: "R", action: qsTr("Recents") },
                    { keys: "T", action: qsTr("Storage") },
                    { keys: "Ctrl+E", action: qsTr("Computer: every volume and folder") },
                    { keys: "Ctrl+H", action: qsTr("Show hidden files") },
                    { keys: "D", action: qsTr("Duplicates") },
                    { keys: "C", action: qsTr("Clean Up") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]

                delegate: RowLayout {
                    required property var modelData
                    spacing: 20

                    Text {
                        Layout.preferredWidth: 96
                        text: modelData.keys
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: theme.accent
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.action
                        font.pixelSize: 12
                        color: theme.foreground
                    }
                }
            }
        }
    }

    // Which program should open this, when the default one is the wrong one.
    Dialog {
        id: openWithDialog
        objectName: "openWithDialog"
        property string targetPath: ""
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(480, win.width - 80)
        height: Math.min(460, win.height - 80)
        modal: true
        title: qsTr("Open with")
        Material.roundedScale: theme.radius
        padding: 0
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Style.radius
        }

        onOpened: {
            openWithField.text = "";
            openWithList.filter = "";
            openWithField.forceActiveFocus();
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            TextField {
                id: openWithField
                Layout.fillWidth: true
                placeholderText: qsTr("Search for a program")
                onTextEdited: openWithList.filter = text.toLowerCase()
            }

            ListView {
                id: openWithList
                property string filter: ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: filter === ""
                       ? backend.appsForOpening()
                       : backend.appsForOpening().filter(function (app) {
                             return app.name.toLowerCase().indexOf(filter) >= 0;
                         })

                delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    width: openWithList.width
                    height: 40
                    radius: Math.min(6, theme.radius)
                    color: appPointer.containsMouse ? Style.hover : "transparent"

                    Image {
                        id: appIcon
                        source: appRow.modelData.icon
                        sourceSize.width: 40
                        sourceSize.height: 40
                        width: 22
                        height: 22
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                    Text {
                        anchors.left: appIcon.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: appRow.modelData.name
                        font.pixelSize: 12
                        color: theme.foreground
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: appPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.openWith(appRow.modelData.path, openWithDialog.targetPath !== "" ? openWithDialog.targetPath : (backend.current.path || ""));
                            openWithDialog.targetPath = "";
                            openWithDialog.close();
                        }
                    }
                }
            }
        }
    }

    // Connect to an SMB, SFTP, WebDAV or FTP server (Ctrl+K, like macOS Finder).
    // Built as a custom Popup so wrapped text and rounded fields never overflow
    // or collide with Material's floating labels.
    Popup {
        id: connectServerDialog
        objectName: "connectServerDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(480, win.width - 64)
        height: connectCol.implicitHeight + 48
        padding: 24
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
        }

        function submit() {
            const uri = serverUriField.text.trim();
            if (uri === "")
                return;
            backend.connectServer(uri, serverNameField.text.trim());
            connectServerDialog.close();
        }

        onOpened: {
            serverUriField.text = "";
            serverNameField.text = "";
            serverUriField.forceActiveFocus();
        }

        ColumnLayout {
            id: connectCol
            width: parent.width
            spacing: 14
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.preferredWidth: 34
                    Layout.preferredHeight: 34
                    radius: 9
                    color: Style.accentSoft
                    Glyph { anchors.centerIn: parent; name: "server"; size: 17; color: theme.accent }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        text: qsTr("Connect to server")
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("SMB, SFTP, WebDAV or FTP via GVfs")
                        font.pixelSize: 11
                        color: Style.muted
                        elide: Text.ElideRight
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: qsTr("Enter a network address such as smb://nas.local/share, sftp://user@host, davs://cloud.example/dav or ftp://server.")
                font.pixelSize: 11
                color: Style.secondary
                wrapMode: Text.Wrap
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                Text { text: qsTr("Server address"); font.pixelSize: 11; font.weight: Font.Medium; color: Style.muted }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: Style.controlRadius
                    color: Style.control
                    border.width: 1.5
                    border.color: serverUriField.activeFocus ? theme.accent : Style.border

                    TextField {
                        id: serverUriField
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 11
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        onAccepted: connectServerDialog.submit()
                    }
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 11; anchors.verticalCenter: parent.verticalCenter
                        visible: serverUriField.text === ""
                        text: "smb://server/share"
                        font.pixelSize: 12
                        color: Style.muted
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 5

                Text { text: qsTr("Optional label"); font.pixelSize: 11; font.weight: Font.Medium; color: Style.muted }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 36
                    radius: Style.controlRadius
                    color: Style.control
                    border.width: 1
                    border.color: serverNameField.activeFocus ? theme.accent : Style.border

                    TextField {
                        id: serverNameField
                        anchors.fill: parent
                        anchors.leftMargin: 11
                        anchors.rightMargin: 11
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        selectByMouse: true
                        onAccepted: connectServerDialog.submit()
                    }
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 11; anchors.verticalCenter: parent.verticalCenter
                        visible: serverNameField.text === ""
                        text: qsTr("e.g. Home NAS")
                        font.pixelSize: 12
                        color: Style.muted
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                spacing: 8

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: cancelSrvTxt.implicitWidth + 24
                    radius: Style.controlRadius
                    color: cancelSrvHover.containsMouse ? Style.controlHover : Style.control
                    border.width: 1
                    border.color: Style.border

                    Text { id: cancelSrvTxt; anchors.centerIn: parent; text: qsTr("Cancel"); font.pixelSize: 12; font.weight: Font.Medium; color: theme.foreground }
                    MouseArea { id: cancelSrvHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: connectServerDialog.close() }
                }

                Rectangle {
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: okSrvTxt.implicitWidth + 28
                    radius: Style.controlRadius
                    color: okSrvHover.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent
                    opacity: serverUriField.text.trim() !== "" ? 1 : 0.55

                    Text { id: okSrvTxt; anchors.centerIn: parent; text: qsTr("Connect"); font.pixelSize: 12; font.weight: Font.DemiBold; color: theme.accentForeground }
                    MouseArea { id: okSrvHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: connectServerDialog.submit() }
                }
            }
        }
    }

    // A search worth keeping gets a name, and a place in the sidebar.
    Dialog {
        id: saveSearchDialog
        objectName: "saveSearchDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: qsTr("Save this search")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Style.radius
        }
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            searchNameField.text = backend.query;
            searchNameField.forceActiveFocus();
            searchNameField.selectAll();
        }
        onAccepted: backend.saveSearch(searchNameField.text)

        TextField {
            id: searchNameField
            objectName: "searchNameField"
            implicitWidth: 320
            placeholderText: qsTr("Name")
            onAccepted: saveSearchDialog.accept()
        }
    }

    AppMenu {
        id: sortMenu
        objectName: "sortMenu"

        AppMenuItem {
            text: qsTr("Date")
            checkable: true
            checked: backend.sortKey === "date"
            onTriggered: backend.setSort("date")
        }
        AppMenuItem {
            text: qsTr("Name")
            checkable: true
            checked: backend.sortKey === "name"
            onTriggered: backend.setSort("name")
        }
        AppMenuItem {
            text: qsTr("Size")
            checkable: true
            checked: backend.sortKey === "size"
            onTriggered: backend.setSort("size")
        }
        AppMenuItem {
            text: qsTr("Kind")
            checkable: true
            checked: backend.sortKey === "kind"
            onTriggered: backend.setSort("kind")
        }
        AppMenuSeparator {}
        AppMenuItem {
            text: qsTr("Newest first")
            checkable: true
            checked: backend.sortDescending
            onTriggered: backend.setSortDescending(true)
        }
        AppMenuItem {
            text: qsTr("Oldest first")
            checkable: true
            checked: !backend.sortDescending
            onTriggered: backend.setSortDescending(false)
        }
    }

    // Three menus, because a menu of items that don't apply leaves holes.
    AppMenu {
        id: fileMenu
        objectName: "fileMenu"
        property int row: -1

        AppMenuItem { text: qsTr("Open"); onTriggered: backend.open(fileMenu.row) }
        AppMenuItem { text: qsTr("Quick look"); onTriggered: quickLook.open() }
        AppMenuItem { text: qsTr("Open with…"); onTriggered: openWithDialog.open() }
        AppMenuItem { text: qsTr("Show in folder"); onTriggered: backend.reveal(fileMenu.row) }
        AppMenuItem { text: qsTr("Open in Files"); onTriggered: backend.revealInFileManager(fileMenu.row) }
        AppMenuItem { text: qsTr("Open in terminal"); onTriggered: backend.openTerminal(backend.current.folder || backend.folder) }
        AppMenuSeparator {}
        AppMenuItem {
            text: qsTr("Browse archive…")
            visible: backend.isArchive(backend.current.path || "")
            height: visible ? implicitHeight : 0
            onTriggered: win.openArchive(backend.current.path || "")
        }
        AppMenuItem {
            text: qsTr("Extract here")
            visible: backend.isArchive(backend.current.path || "")
            height: visible ? implicitHeight : 0
            onTriggered: backend.extractArchive(backend.current.path || "")
        }
        AppMenuItem { text: qsTr("Compress to a .zip"); onTriggered: backend.compressPaths(win.pickedPaths()) }
        AppMenuItem {
            text: qsTr("Calculate size")
            visible: backend.current.isDir === true
            height: visible ? implicitHeight : 0
            onTriggered: backend.calculateSize(backend.current.path || "")
        }
        AppMenuSeparator {}
        AppMenuItem {
            text: win.selectedCount > 1 ? qsTr("Transfer %n files to folder…", "", win.selectedCount) : qsTr("Transfer to folder…")
            onTriggered: win.openTransfer(false)
        }
        AppMenuItem { text: qsTr("Rename…"); onTriggered: win.askRename() }
        AppMenuItem {
            text: win.selectedCount > 1 ? qsTr("Copy (%n)", "", win.selectedCount) : qsTr("Copy")
            onTriggered: backend.copyToClipboard(win.pickedPaths())
        }
        AppMenuItem {
            text: win.selectedCount > 1 ? qsTr("Cut (%n)", "", win.selectedCount) : qsTr("Cut")
            onTriggered: backend.cutToClipboard(win.pickedPaths())
        }
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(backend.current.path || "") }
        AppMenuItem { text: qsTr("Pin the folder"); onTriggered: backend.pinPath(backend.current.folder || "") }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Paste here"); onTriggered: backend.pasteInto(backend.current.folder || backend.folder) }
        AppMenuItem { text: qsTr("New folder here"); onTriggered: backend.newFolder() }
        AppMenuSeparator {}
        AppMenuItem {
            text: win.selectedCount > 1 ? qsTr("Move %n files to the trash", "", win.selectedCount) : qsTr("Move to the trash")
            onTriggered: backend.trashPaths(win.pickedPaths())
        }
    }

    AppMenu {
        id: appMenu
        objectName: "appMenu"
        property int row: -1

        AppMenuItem { text: qsTr("Open"); onTriggered: backend.open(appMenu.row) }
        AppMenuItem { text: qsTr("Show in folder"); onTriggered: backend.reveal(appMenu.row) }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(backend.current.path || "") }
        AppMenuItem { text: qsTr("Pin the folder"); onTriggered: backend.pinPath(backend.current.folder || "") }
    }

    // The folder itself, not a file in it.
    AppMenu {
        id: backgroundMenu

        AppMenuItem { text: qsTr("New folder here"); onTriggered: backend.newFolder() }
        AppMenuItem { text: qsTr("Paste here"); onTriggered: backend.pasteInto(backend.folder) }
        AppMenuItem { text: qsTr("Open in terminal"); onTriggered: backend.openTerminal(backend.folder) }
        AppMenuItem { text: qsTr("Pin this folder"); onTriggered: backend.addFavorite() }
        AppMenuSeparator {}
        AppMenuItem {
            text: qsTr("Show hidden files")
            checkable: true
            checked: backend.showHidden
            onTriggered: backend.setShowHidden(!backend.showHidden)
        }
        AppMenuItem {
            text: qsTr("Sort by name")
            onTriggered: backend.setSort("name")
        }
    }

    // A volume, from Computer.
    AppMenu {
        id: placeMenu
        property var place: ({})

        AppMenuItem { text: qsTr("Open"); onTriggered: backend.navigate(placeMenu.place.path) }
        AppMenuItem { text: qsTr("Open in terminal"); onTriggered: backend.openTerminal(placeMenu.place.path) }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(placeMenu.place.path || "") }
        AppMenuItem {
            text: qsTr("Show hidden files")
            checkable: true
            checked: backend.showHidden
            onTriggered: backend.setShowHidden(!backend.showHidden)
        }
    }

    AppMenu {
        id: trashMenu
        objectName: "trashMenu"
        property int row: -1

        AppMenuItem { text: qsTr("Put back"); onTriggered: backend.restorePaths(win.pickedPaths()) }
        AppMenuItem { text: qsTr("Empty the trash"); onTriggered: backend.emptyTrash() }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(backend.current.path || "") }
    }

    // A short word about what just happened.
    Rectangle {
        id: toast
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: toastText.implicitWidth + 32
        height: 36
        radius: 18
        color: theme.colors.darker_background || Qt.darker(theme.background, 1.3)
        border.width: 1
        border.color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.14)
        visible: opacity > 0
        opacity: backend.message !== "" ? 1 : 0
        z: 10
        Behavior on opacity { NumberAnimation { duration: 140 } }

        Text {
            id: toastText
            anchors.centerIn: parent
            text: backend.message
            font.pixelSize: 12
            color: theme.foreground
        }

        Timer {
            running: backend.message !== ""
            interval: 4200
            onTriggered: backend.clearMessage()
        }
    }

    // The window itself starts with the keyboard, so single-key shortcuts
    // work at once; the search field takes it when it is asked for.
    Component.onCompleted: root.forceActiveFocus()

    // The model is asked only when the grammar found nothing, and only if it
    // has been turned on. Its answer still goes through this app's own filter.
    Timer {
        id: assistantDebounce
        interval: 800
        onTriggered: if (assistant.enabled && backend.query.length > 2 && !assistant.busy) assistant.interpret(backend.query)
    }

    Connections {
        target: backend
        function onQueryChanged() {
            if (assistant.enabled && backend.query.length > 2 && backend.fileCount === 0)
                assistantDebounce.restart();
            else
                assistantDebounce.stop();
        }
    }

    Connections {
        target: assistant
        function onUnderstood(filter, explanation) { backend.applyAssistantFilter(filter, explanation); }
        function onFailed(message) { backend.showMessage(message); }
    }

    // Marta / Raycast-style Command Palette (Ctrl+Shift+P): type any action
    // without touching the mouse or cluttering the toolbar.
    Popup {
        id: commandPalette
        objectName: "commandPalette"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(520, win.width - 64)
        height: Math.min(420, win.height - 80)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
            clip: true
        }

        property string queryText: ""
        property int pickedIdx: 0

        readonly property var allCommands: [
            { id: "columns", icon: "columns", label: qsTr("Switch to Columns view"), keys: "Ctrl+3" },
            { id: "grid", icon: "grid", label: qsTr("Switch to Grid view"), keys: "Ctrl+1" },
            { id: "list", icon: "list", label: qsTr("Switch to List view"), keys: "Ctrl+2" },
            { id: "newtab", icon: "add", label: qsTr("Open new tab"), keys: "Ctrl+T" },
            { id: "split", icon: "split", label: qsTr("Toggle split pane"), keys: "Ctrl+Alt+N" },
            { id: "connect", icon: "server", label: qsTr("Connect to server…"), keys: "Ctrl+K" },
            { id: "addcloud", icon: "cloud", label: qsTr("Add cloud drive…"), keys: "" },
            { id: "settings", icon: "settings", label: qsTr("Open Settings"), keys: "Ctrl+," },
            { id: "path", icon: "edit", label: qsTr("Type a path"), keys: "Ctrl+L" },
            { id: "newfolder", icon: "folder", label: qsTr("New folder here"), keys: "Ctrl+Shift+N" },
            { id: "transfer", icon: "forward", label: qsTr("Transfer to folder…"), keys: "Ctrl+M" },
            { id: "batchrename", icon: "edit", label: qsTr("Batch rename…"), keys: "F2" },
            { id: "savews", icon: "split", label: qsTr("Save workspace…"), keys: "" },
            { id: "terminal", icon: "terminal", label: qsTr("Open in terminal"), keys: "Ctrl+Alt+T" },
            { id: "hidden", icon: "eye", label: qsTr("Show hidden files"), keys: "Ctrl+H" },
            { id: "inspector", icon: "info", label: qsTr("Show or hide the inspector"), keys: "I" },
            { id: "storage", icon: "storage", label: qsTr("Storage"), keys: "T" },
            { id: "duplicates", icon: "duplicates", label: qsTr("Duplicates"), keys: "D" },
            { id: "cleanup", icon: "cleanup", label: qsTr("Clean Up"), keys: "C" },
            { id: "hollywood", icon: "sparkle", label: qsTr("Toggle Hollywood Mode"), keys: "Ctrl+Shift+H" },
            { id: "welcome", icon: "home", label: qsTr("Show the welcome again"), keys: "" },
            { id: "shortcuts", icon: "keyboard", label: qsTr("Shortcuts"), keys: "?" }
        ]

        readonly property var filteredCommands: {
            const q = queryText.trim().toLowerCase();
            if (q === "")
                return allCommands;
            return allCommands.filter(function (c) {
                return c.label.toLowerCase().indexOf(q) >= 0 || c.id.indexOf(q) >= 0;
            });
        }

        function runCommand(id) {
            commandPalette.close();
            if (id === "columns") backend.setLayout("columns");
            else if (id === "grid") backend.setLayout("grid");
            else if (id === "list") backend.setLayout("list");
            else if (id === "newtab") win.newTab(backend.section === "folder" ? backend.folder : "");
            else if (id === "split") win.splitOpen = !win.splitOpen;
            else if (id === "connect") connectServerDialog.open();
            else if (id === "addcloud") win.openCloudConnect("drive");
            else if (id === "settings") win.openSettings(0);
            else if (id === "path") win.openPathEditor();
            else if (id === "newfolder") backend.newFolder();
            else if (id === "transfer") win.openTransfer(false);
            else if (id === "batchrename") win.openBatchRename();
            else if (id === "savews") saveWorkspaceDialog.open();
            else if (id === "terminal") backend.openTerminal(backend.current.folder || backend.folder);
            else if (id === "hidden") backend.setShowHidden(!backend.showHidden);
            else if (id === "inspector") backend.toggleInspector();
            else if (id === "storage") backend.setSection("storage");
            else if (id === "duplicates") backend.setSection("duplicates");
            else if (id === "cleanup") backend.setSection("cleanup");
            else if (id === "hollywood") backend.setHollywoodMode(!backend.hollywoodMode);
            else if (id === "welcome") backend.showWelcome();
            else if (id === "shortcuts") help.open();
        }

        onOpened: {
            queryText = "";
            pickedIdx = 0;
            cmdField.text = "";
            cmdField.forceActiveFocus();
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 50

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 10

                    Glyph { name: "search"; size: 16; color: theme.accent }
                    TextField {
                        id: cmdField
                        Layout.fillWidth: true
                        color: theme.foreground
                        font.pixelSize: 13
                        background: Item {}
                        padding: 0
                        selectByMouse: true
                        onTextEdited: {
                            commandPalette.queryText = text;
                            commandPalette.pickedIdx = 0;
                        }
                        onAccepted: {
                            if (commandPalette.filteredCommands.length > 0) {
                                const idx = Math.min(commandPalette.pickedIdx, commandPalette.filteredCommands.length - 1);
                                commandPalette.runCommand(commandPalette.filteredCommands[idx].id);
                            }
                        }
                        Keys.onDownPressed: commandPalette.pickedIdx = Math.min(commandPalette.filteredCommands.length - 1, commandPalette.pickedIdx + 1)
                        Keys.onUpPressed: commandPalette.pickedIdx = Math.max(0, commandPalette.pickedIdx - 1)
                    }
                }
                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 42
                    anchors.verticalCenter: parent.verticalCenter
                    visible: cmdField.text === ""
                    text: qsTr("Type a command…")
                    font.pixelSize: 13
                    color: Style.muted
                }
                Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
            }

            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                topMargin: 6
                bottomMargin: 6
                spacing: 2
                model: commandPalette.filteredCommands
                boundsBehavior: Flickable.StopAtBounds

                delegate: Item {
                    id: cmdRow
                    required property var modelData
                    required property int index
                    width: ListView.view ? ListView.view.width : 0
                    height: 36

                    readonly property bool active: cmdRow.index === commandPalette.pickedIdx

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        radius: Style.smallRadius
                        color: cmdRow.active ? theme.accent
                             : cmdMouse.containsMouse ? Style.hover : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 10

                            Glyph {
                                name: cmdRow.modelData.icon
                                size: 14
                                color: cmdRow.active ? theme.accentForeground : Style.secondary
                            }
                            Text {
                                Layout.fillWidth: true
                                text: cmdRow.modelData.label
                                font.pixelSize: 12
                                font.weight: cmdRow.active ? Font.DemiBold : Font.Normal
                                color: cmdRow.active ? theme.accentForeground : theme.foreground
                                elide: Text.ElideRight
                            }
                            Text {
                                visible: cmdRow.modelData.keys !== ""
                                text: cmdRow.modelData.keys
                                font.pixelSize: 10
                                font.family: "monospace"
                                color: cmdRow.active ? theme.accentForeground : Style.muted
                                opacity: cmdRow.active ? 0.85 : 1
                            }
                        }
                    }

                    MouseArea {
                        id: cmdMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: commandPalette.pickedIdx = cmdRow.index
                        onClicked: commandPalette.runCommand(cmdRow.modelData.id)
                    }
                }
            }
        }
    }

    // Universal Archive Browser & Extractor popup.
    Popup {
        id: archivePopup
        objectName: "archivePopup"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(680, win.width - 64)
        height: Math.min(540, win.height - 64)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
            clip: true
        }

        ArchiveDialog {
            id: archiveDialog
            anchors.fill: parent
            onCloseAsked: archivePopup.close()
        }
    }

    // Batch Rename sheet.
    Popup {
        id: batchRenamePopup
        objectName: "batchRenamePopup"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(640, win.width - 64)
        height: Math.min(520, win.height - 64)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
            clip: true
        }

        BatchRenameDialog {
            id: batchRenameDialog
            anchors.fill: parent
            onCloseAsked: batchRenamePopup.close()
        }
    }

    // Save current tabs + split pane + layout as a named Workspace.
    Popup {
        id: saveWorkspaceDialog
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(420, win.width - 64)
        height: wsCol.implicitHeight + 48
        padding: 24
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
        }

        function submit() {
            const name = wsNameField.text.trim();
            if (name === "")
                return;
            win.syncActiveTab();
            backend.saveWorkspace(name, {
                tabs: win.tabs.slice(),
                activeTab: win.activeTab,
                splitOpen: win.splitOpen,
                splitFolder: splitPane.folderPath,
                layout: backend.layout
            });
            saveWorkspaceDialog.close();
        }

        onOpened: {
            wsNameField.text = "";
            wsNameField.forceActiveFocus();
        }

        ColumnLayout {
            id: wsCol
            width: parent.width
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Text { text: qsTr("Save workspace"); font.pixelSize: 15; font.weight: Font.DemiBold; color: theme.foreground }
            Text {
                Layout.fillWidth: true
                text: qsTr("Saves your open tabs, split pane folder and view layout to the sidebar.")
                font.pixelSize: 11; color: Style.secondary; wrapMode: Text.Wrap
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 36; radius: Style.controlRadius
                color: Style.control; border.width: 1.5; border.color: wsNameField.activeFocus ? theme.accent : Style.border
                TextField {
                    id: wsNameField
                    anchors.fill: parent; anchors.leftMargin: 11; anchors.rightMargin: 11
                    color: theme.foreground
                    font.pixelSize: 12
                    background: Item {}
                    padding: 0
                    verticalAlignment: TextInput.AlignVCenter
                    onAccepted: saveWorkspaceDialog.submit()
                }
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 11; anchors.verticalCenter: parent.verticalCenter
                    visible: wsNameField.text === ""
                    text: qsTr("e.g. Work, Photos, Media")
                    font.pixelSize: 12; color: Style.muted
                }
            }
            RowLayout {
                Layout.fillWidth: true; spacing: 8
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredHeight: 32; Layout.preferredWidth: cWsT.implicitWidth + 22; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: Style.border
                    Text { id: cWsT; anchors.centerIn: parent; text: qsTr("Cancel"); font.pixelSize: 12; color: theme.foreground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: saveWorkspaceDialog.close() }
                }
                Rectangle {
                    Layout.preferredHeight: 32; Layout.preferredWidth: sWsT.implicitWidth + 26; radius: Style.controlRadius
                    color: theme.accent
                    Text { id: sWsT; anchors.centerIn: parent; text: qsTr("Save"); font.pixelSize: 12; font.weight: Font.DemiBold; color: theme.accentForeground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: saveWorkspaceDialog.submit() }
                }
            }
        }
    }

    // Full-filesystem Transfer to Folder picker popup.
    Popup {
        id: transferPopup
        objectName: "transferPopup"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(720, win.width - 64)
        height: Math.min(560, win.height - 64)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
            clip: true
        }

        TransferDialog {
            id: transferDialog
            anchors.fill: parent
            onCloseAsked: transferPopup.close()
        }
    }

    // One-click Cloud Drive setup popup (Google Drive, OneDrive, Dropbox, Nextcloud…).
    Popup {
        id: cloudConnectPopup
        objectName: "cloudConnectPopup"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(580, win.width - 64)
        height: Math.min(590, win.height - 64)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
            clip: true
        }
        onClosed: backend.cancelCloudAuth()

        CloudConnectDialog {
            id: cloudConnectDialog
            anchors.fill: parent
            onCloseAsked: cloudConnectPopup.close()
        }
    }

    // Full Settings panel (Ctrl+,): General, Network & Cloud, Search & AI, Library.
    Popup {
        id: settingsPopup
        objectName: "settingsPopup"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(760, win.width - 64)
        height: Math.min(580, win.height - 64)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.35 : 0.58) }
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Math.max(16, Style.radius)
            clip: true
        }

        SettingsView {
            id: settingsView
            anchors.fill: parent
            onCloseAsked: settingsPopup.close()
            onConnectServerAsked: connectServerDialog.open()
            onAddCloudAsked: provider => win.openCloudConnect(provider)
            onShowWelcomeAsked: backend.showWelcome()
            onShowShortcutsAsked: help.open()
        }
    }

    // ------------------------------------------------------------ keys

    Shortcut { sequence: "?"; enabled: !win.typing; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing && !quickLook.opened; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; enabled: !win.typing && backend.fileCount > 0; onActivated: quickLook.opened ? quickLook.close() : quickLook.open() }
    Shortcut { sequence: "Return"; enabled: !win.typing && !quickLook.opened; onActivated: backend.open(backend.selectedIndex) }
    Shortcut { sequence: "Shift+Return"; enabled: !win.typing && !quickLook.opened; onActivated: backend.reveal(backend.selectedIndex) }
    Shortcut { sequence: "Delete"; enabled: !win.typing && !quickLook.opened; onActivated: backend.trashPaths(win.pickedPaths()) }
    Shortcut { sequence: "Ctrl+V"; enabled: !win.typing; onActivated: backend.pasteInto(backend.folder) }
    Shortcut { sequence: "Ctrl+M"; enabled: !win.typing && win.pickedPaths().length > 0; onActivated: win.openTransfer(false) }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !win.typing; onActivated: backend.newFolder() }
    Shortcut { sequence: "F2"; enabled: !win.typing && !backend.current.isApp; onActivated: win.askRename() }
    // The menu key, for the keyboard: the same menu the right button opens.
    Shortcut { sequence: "Shift+F10"; enabled: !win.typing && backend.fileCount > 0; onActivated: win.openContextMenu(backend.selectedIndex) }
    Shortcut { sequence: "Ctrl+Alt+T"; enabled: !win.typing; onActivated: backend.openTerminal(backend.current.folder || backend.folder) }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.openSettings(0) }
    Shortcut { sequence: "Ctrl+D"; enabled: !win.typing && backend.query !== ""; onActivated: saveSearchDialog.open() }
    Shortcut { sequence: "Ctrl+C"; enabled: !win.typing; onActivated: backend.copyToClipboard(win.pickedPaths()) }
    Shortcut { sequence: "Ctrl+X"; enabled: !win.typing; onActivated: backend.cutToClipboard(win.pickedPaths()) }
    Shortcut { sequence: "Ctrl+Z"; enabled: !win.typing; onActivated: backend.undo() }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+Right"; enabled: !win.typing; onActivated: backend.goForward() }
    Shortcut { sequence: "Alt+Right"; enabled: !win.typing; onActivated: backend.goForward() }
    Shortcut { sequence: "/"; enabled: !win.typing; onActivated: win.focusSearch() }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.focusSearch() }
    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: win.picked = ({}) }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.goBack() }
    Shortcut { sequence: "Alt+Up"; enabled: !win.typing; onActivated: backend.goUp() }
    Shortcut { sequence: "H"; enabled: !win.typing; onActivated: backend.goHome() }
    Shortcut { sequence: "R"; enabled: !win.typing; onActivated: backend.setSection("recents") }
    Shortcut { sequence: "T"; enabled: !win.typing; onActivated: backend.setSection("storage") }
    Shortcut { sequence: "Ctrl+E"; enabled: !win.typing; onActivated: backend.setSection("computer") }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.typing; onActivated: backend.setShowHidden(!backend.showHidden) }
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: backend.setSection("images") }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: backend.setSection("videos") }
    Shortcut { sequence: "3"; enabled: !win.typing; onActivated: backend.setSection("music") }
    Shortcut { sequence: "4"; enabled: !win.typing; onActivated: backend.setSection("documents") }
    Shortcut { sequence: "5"; enabled: !win.typing; onActivated: backend.setSection("archives") }
    Shortcut { sequence: "6"; enabled: !win.typing; onActivated: backend.setSection("apps") }
    Shortcut { sequence: "D"; enabled: !win.typing; onActivated: backend.setSection("duplicates") }
    Shortcut { sequence: "C"; enabled: !win.typing; onActivated: backend.setSection("cleanup") }
    Shortcut { sequence: "V"; enabled: !win.typing; onActivated: backend.cycleLayout() }
    Shortcut { sequence: "G"; enabled: !win.typing; onActivated: backend.setLayout("grid") }
    Shortcut { sequence: "L"; enabled: !win.typing; onActivated: backend.setLayout("list") }
    Shortcut { sequence: "Ctrl+1"; onActivated: backend.setLayout("grid") }
    Shortcut { sequence: "Ctrl+2"; onActivated: backend.setLayout("list") }
    Shortcut { sequence: "Ctrl+3"; onActivated: backend.setLayout("columns") }
    Shortcut { sequence: "Ctrl+L"; onActivated: win.openPathEditor() }
    Shortcut { sequence: "Ctrl+K"; onActivated: connectServerDialog.open() }
    Shortcut { sequence: "Ctrl+Shift+P"; onActivated: commandPalette.opened ? commandPalette.close() : commandPalette.open() }
    Shortcut { sequence: "Ctrl+Shift+H"; onActivated: backend.setHollywoodMode(!backend.hollywoodMode) }
    Shortcut { sequence: "Ctrl+T"; onActivated: win.newTab(backend.section === "folder" ? backend.folder : "") }
    Shortcut { sequence: "Ctrl+W"; enabled: win.tabs.length > 1; onActivated: win.closeTab(win.activeTab) }
    Shortcut { sequence: "Ctrl+Tab"; enabled: win.tabs.length > 1; onActivated: win.switchTab((win.activeTab + 1) % win.tabs.length) }
    Shortcut { sequence: "Ctrl+Alt+N"; onActivated: win.splitOpen = !win.splitOpen }
    Shortcut { sequence: "Ctrl+P"; enabled: !win.typing; onActivated: backend.addFavorite() }
    // Seamless arrow-key navigation across ALL three views (Columns, List & Grid).
    Shortcut {
        sequence: "Up"
        enabled: !win.typing && !quickLook.opened && backend.view === "library"
        onActivated: {
            if (backend.layout === "columns")
                millerView.stepVertical(-1);
            else if (backend.layout === "grid")
                backend.selectNext(-filesView.columns);
            else
                backend.selectNext(-1);
        }
    }
    Shortcut {
        sequence: "Down"
        enabled: !win.typing && !quickLook.opened && backend.view === "library"
        onActivated: {
            if (backend.layout === "columns")
                millerView.stepVertical(1);
            else if (backend.layout === "grid")
                backend.selectNext(filesView.columns);
            else
                backend.selectNext(1);
        }
    }
    Shortcut {
        sequence: "Right"
        enabled: !win.typing && !quickLook.opened && backend.view === "library"
        onActivated: {
            if (backend.layout === "columns")
                millerView.stepRight();
            else
                backend.selectNext(1);
        }
    }
    Shortcut {
        sequence: "Left"
        enabled: !win.typing && !quickLook.opened && backend.view === "library"
        onActivated: {
            if (backend.layout === "columns")
                millerView.stepLeft();
            else
                backend.selectNext(-1);
        }
    }
    Shortcut { sequence: "I"; enabled: !win.typing; onActivated: backend.toggleInspector() }
    Shortcut { sequence: "S"; enabled: !win.typing; onActivated: backend.cycleSort() }
    Shortcut { sequence: "+"; enabled: !win.typing; onActivated: backend.zoom(40) }
    Shortcut { sequence: "-"; enabled: !win.typing; onActivated: backend.zoom(-40) }
    Shortcut {
        sequence: "Ctrl+A"
        enabled: !win.typing
        onActivated: {
            let all = {};
            for (let i = 0; i < backend.fileCount; ++i) {
                const p = backend.pathAt(i);
                if (p !== "")
                    all[p] = true;
            }
            win.picked = all;
        }
    }
    Shortcut {
        sequence: "Left"
        enabled: quickLook.opened
        onActivated: backend.selectNext(-1)
    }
    Shortcut {
        sequence: "Right"
        enabled: quickLook.opened
        onActivated: backend.selectNext(1)
    }
}
