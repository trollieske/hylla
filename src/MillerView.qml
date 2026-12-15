import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// Finder-style column browser (Hylla's default view):
// - Inside a folder: walks the directory tree (parents -> current -> subfolder
//   contents) with two-tier Apple selection (neutral trail in ancestor columns,
//   accent pill on the active item), mini thumbnails, resizable dividers, and
//   full arrow-key navigation.
// - Inside any shelf or search: groups by folder in column 1, lists matching
//   files in column 2, and shows a crisp inline preview in column 3 when the
//   Inspector is closed.
Item {
    id: view
    clip: true

    signal backgroundContext()

    readonly property bool folderMode: backend.section === "folder"

    // Folder-tree columns.
    property var columns: []
    property var preview: ({ path: "", name: "", rows: [] })

    // User-dragged widths per column index (empty means balanced auto width).
    property var customWidths: ({})

    // Shelf / search columns.
    property var groups: []
    property string selectedGroup: ""
    property var shelfEntries: []

    function columnWidthFor(idx, fallback) {
        const w = customWidths[idx];
        return w !== undefined ? w : fallback;
    }

    function setCustomWidth(idx, width) {
        let next = Object.assign({}, customWidths);
        next[idx] = Math.max(140, Math.min(420, Math.round(width)));
        customWidths = next;
    }

    function resetCustomWidth(idx) {
        let next = Object.assign({}, customWidths);
        delete next[idx];
        customWidths = next;
    }

    function rebuild() {
        if (!view.visible)
            return;
        if (folderMode) {
            const chain = backend.folderChain();
            const made = [];
            for (let i = 0; i < chain.length; ++i) {
                made.push({
                    name: chain[i].name,
                    path: chain[i].path,
                    rows: backend.listing(chain[i].path),
                    last: i === chain.length - 1
                });
            }
            // Avoid tearing down column ListViews (and resetting scroll position)
            // when the folder chain and row counts have not actually changed.
            let same = made.length === columns.length;
            for (let i = 0; same && i < made.length; ++i) {
                if (made[i].path !== columns[i].path || made[i].rows.length !== columns[i].rows.length)
                    same = false;
                else if (made[i].rows.length > 0 && made[i].rows[0].path !== columns[i].rows[0].path)
                    same = false;
            }
            if (!same)
                columns = made;
            updatePreview();
        } else {
            const nextGroups = backend.columnGroups();
            groups = nextGroups;
            let keep = false;
            for (let i = 0; i < nextGroups.length; ++i) {
                if (nextGroups[i].key === selectedGroup) {
                    keep = true;
                    break;
                }
            }
            if (!keep)
                selectedGroup = "";
            shelfEntries = backend.columnEntries(selectedGroup);
            updatePreview();
        }
    }

    function pickGroup(key) {
        selectedGroup = key;
        shelfEntries = backend.columnEntries(selectedGroup);
        if (shelfEntries.length > 0)
            backend.select(shelfEntries[0].row);
    }

    function stepVertical(delta) {
        if (folderMode) {
            if (columns.length === 0)
                return;
            const rows = columns[columns.length - 1].rows || [];
            if (rows.length === 0)
                return;
            const curPath = (backend.current && backend.current.path) ? String(backend.current.path) : "";
            let idx = -1;
            for (let i = 0; i < rows.length; ++i) {
                if (rows[i].path === curPath) {
                    idx = i;
                    break;
                }
            }
            const next = idx < 0 ? (delta >= 0 ? 0 : rows.length - 1)
                                 : Math.max(0, Math.min(rows.length - 1, idx + delta));
            const targetPath = rows[next].path;
            const rowIdx = backend.rowForPath(targetPath);
            if (rowIdx >= 0) {
                win.picked = ({});
                backend.select(rowIdx);
            }
        } else {
            if (shelfEntries.length === 0)
                return;
            let idx = -1;
            for (let i = 0; i < shelfEntries.length; ++i) {
                if (shelfEntries[i].row === backend.selectedIndex) {
                    idx = i;
                    break;
                }
            }
            const next = idx < 0 ? (delta >= 0 ? 0 : shelfEntries.length - 1)
                                 : Math.max(0, Math.min(shelfEntries.length - 1, idx + delta));
            win.picked = ({});
            backend.select(shelfEntries[next].row);
        }
    }

    function stepRight() {
        const current = backend.current || ({});
        if (folderMode) {
            if (current.isDir === true && current.path)
                backend.navigate(current.path);
        } else if (groups.length > 1) {
            let idx = 0;
            for (let i = 0; i < groups.length; ++i) {
                if (groups[i].key === selectedGroup) {
                    idx = i;
                    break;
                }
            }
            pickGroup(groups[(idx + 1) % groups.length].key);
        }
    }

    function stepLeft() {
        if (folderMode) {
            backend.goUp();
        } else if (selectedGroup !== "") {
            pickGroup("");
        }
    }

    function updatePreview() {
        if (!view.visible)
            return;
        const current = backend.current || ({});
        const picked = current.path || "";
        // On remote/cloud FUSE mounts, don't speculatively open an empty 4th
        // preview column before the user explicitly clicks into that subfolder.
        if (current.isDir === true && picked !== "" && !backend.isRemotePath(picked)) {
            preview = { path: picked, name: current.name || "", rows: backend.listing(picked) };
        } else {
            preview = { path: "", name: "", rows: [] };
        }
    }

    function iconFor(item) {
        if (item.isDir)
            return "folder";
        if (item.isApp)
            return "apps";
        if (item.preview === "image")
            return "images";
        if (item.preview === "video")
            return "videos";
        if (item.preview === "audio")
            return "music";
        return "documents";
    }

    Connections {
        target: backend
        function onViewChanged() { view.selectedGroup = ""; view.rebuild(); }
        function onIndexChanged() { view.rebuild(); }
        function onShowHiddenChanged() { view.rebuild(); }
        function onSelectedChanged() { view.updatePreview(); }
        function onListingReady() { view.rebuild(); }
    }

    onVisibleChanged: if (visible) rebuild()
    Component.onCompleted: rebuild()

    // --------------------------------------------------------- folder columns
    RowLayout {
        anchors.fill: parent
        spacing: 0
        visible: view.folderMode

        Repeater {
            model: view.columns

            delegate: Item {
                id: column
                required property var modelData
                required property int index

                readonly property string currentPath: (backend.current && backend.current.path) ? String(backend.current.path) : ""
                readonly property string leadsTo: column.index + 1 < view.columns.length
                                                   ? view.columns[column.index + 1].path
                                                   : (view.preview.path !== "" ? view.preview.path : column.currentPath)
                readonly property string dropPath: column.modelData.path
                readonly property bool isColumnDrop: win.dropTargetPath === column.modelData.path
                readonly property bool hasCustomWidth: view.customWidths[column.index] !== undefined
                // Adapt visible ancestor columns to available width so the
                // active rightmost column is NEVER clipped off the window edge.
                readonly property int maxVisibleCols: view.width < 380 ? 1 : view.width < 560 ? 2 : 3
                visible: column.index >= view.columns.length - maxVisibleCols

                Layout.fillWidth: !hasCustomWidth
                Layout.minimumWidth: hasCustomWidth ? view.columnWidthFor(column.index, 220) : 130
                Layout.preferredWidth: view.columnWidthFor(column.index, 230)
                Layout.maximumWidth: hasCustomWidth ? view.columnWidthFor(column.index, 220) : 340
                Layout.fillHeight: true

                // Subtle highlight when dropping onto empty space of a column.
                Rectangle {
                    anchors.fill: parent
                    color: column.isColumnDrop ? Style.dropFill : "transparent"
                    border.width: column.isColumnDrop ? 1.5 : 0
                    border.color: theme.accent
                    Behavior on color { ColorAnimation { duration: 100 } }
                }

                // Lasso / rubber-band selection & click-outside-to-deselect
                // active ONLY on the rightmost active column (never blocks
                // ancestor column clicks or the vertical scrollbar!).
                MouseArea {
                    id: colBand
                    anchors.fill: parent
                    anchors.topMargin: 30
                    anchors.rightMargin: 14
                    z: 15
                    enabled: column.modelData.last
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    preventStealing: true
                    property real startX: 0
                    property real startY: 0
                    property real curX: 0
                    property real curY: 0
                    property bool dragging: false
                    property bool additive: false

                    function hitRow(mx, my) {
                        if (mx < 10 || mx > width - 10)
                            return false;
                        const contentPosY = my + columnList.contentY - columnList.topMargin;
                        if (contentPosY < 0)
                            return false;
                        const idx = Math.floor(contentPosY / 32);
                        return idx >= 0 && idx < column.modelData.rows.length;
                    }

                    function updateColSelection() {
                        const y1 = Math.min(startY, curY);
                        const y2 = Math.max(startY, curY);
                        const baseY = columnList.topMargin - columnList.contentY;
                        const rowH = 32;
                        const rows = column.modelData.rows;
                        const paths = [];
                        let firstRow = -1;
                        for (let i = 0; i < rows.length; ++i) {
                            const top = baseY + i * rowH;
                            if (top + rowH >= y1 && top <= y2) {
                                paths.push(rows[i].path);
                                if (firstRow < 0) {
                                    const r = backend.rowForPath(rows[i].path);
                                    if (r >= 0) firstRow = r;
                                }
                            }
                        }
                        win.setPickedPaths(paths, additive);
                        if (firstRow >= 0)
                            backend.select(firstRow);
                        else if (!additive)
                            backend.select(-1);
                    }

                    onPressed: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            if (hitRow(mouse.x, mouse.y)) {
                                mouse.accepted = false;
                                return;
                            }
                            view.backgroundContext();
                            return;
                        }
                        if (hitRow(mouse.x, mouse.y) && !(mouse.modifiers & Qt.ShiftModifier)) {
                            mouse.accepted = false;
                            return;
                        }
                        win.closeSearch();
                        startX = mouse.x; startY = mouse.y;
                        curX = mouse.x; curY = mouse.y;
                        dragging = false;
                        additive = (mouse.modifiers & Qt.ControlModifier) !== 0;
                    }
                    onPositionChanged: mouse => {
                        if (!(mouse.buttons & Qt.LeftButton))
                            return;
                        curX = mouse.x; curY = mouse.y;
                        if (!dragging && (Math.abs(curX - startX) > 4 || Math.abs(curY - startY) > 4))
                            dragging = true;
                        if (dragging)
                            updateColSelection();
                    }
                    onReleased: mouse => {
                        if (mouse.button === Qt.LeftButton && !dragging && !additive) {
                            win.picked = ({});
                            backend.select(-1);
                        }
                        dragging = false;
                    }
                    onCanceled: dragging = false
                }

                Rectangle {
                    visible: colBand.dragging
                    z: 25
                    x: Math.min(colBand.startX, colBand.curX)
                    y: 30 + Math.min(colBand.startY, colBand.curY)
                    width: Math.abs(colBand.curX - colBand.startX)
                    height: Math.abs(colBand.curY - colBand.startY)
                    radius: 4
                    color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, theme.light ? 0.16 : 0.22)
                    border.width: 1.5
                    border.color: theme.accent
                }

                // Column header.
                Item {
                    id: colHeader
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 30

                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 14
                        anchors.right: colCount.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: column.modelData.name
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: column.modelData.last ? theme.foreground : Style.secondary
                        elide: Text.ElideMiddle
                    }
                    Text {
                        id: colCount
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: column.modelData.rows.length > 0 ? String(column.modelData.rows.length) : ""
                        font.pixelSize: 10
                        color: Style.muted
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: Style.hairline
                    }
                }

                DropArea {
                    anchors.fill: parent
                    onEntered: drag => {
                        drag.accept(Qt.MoveAction);
                        win.dropTargetPath = column.modelData.path;
                    }
                    onExited: if (win.dropTargetPath === column.modelData.path)
                        win.dropTargetPath = "";
                    onDropped: drop => {
                        const sources = backend.dropSources(drop.urls);
                        if (sources.length > 0)
                            backend.movePaths(sources, column.modelData.path);
                    }
                }

                ListView {
                    id: columnList
                    anchors.top: colHeader.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    topMargin: 5
                    bottomMargin: 8
                    clip: true
                    spacing: 2
                    model: column.modelData.rows
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    cacheBuffer: 600

                    // Keep the selected row scrolled into view on keyboard movement.
                    Connections {
                        target: backend
                        function onSelectedChanged() {
                            if (!column.modelData.last)
                                return;
                            const target = (backend.current && backend.current.path) ? String(backend.current.path) : "";
                            if (target === "")
                                return;
                            for (let i = 0; i < column.modelData.rows.length; ++i) {
                                if (column.modelData.rows[i].path === target) {
                                    columnList.positionViewAtIndex(i, ListView.Contain);
                                    break;
                                }
                            }
                        }
                    }

                    delegate: Item {
                        id: row
                        required property var modelData

                        width: columnList.width
                        height: 30
                        readonly property bool picked: row.modelData.path === column.leadsTo
                        readonly property bool multiPicked: win.pathIsPicked(row.modelData.path)
                        // Honest two-tier selection: when multi-selecting, ONLY
                        // items in win.picked highlight so unselecting 1 file
                        // after Ctrl+A immediately turns off its highlight!
                        readonly property bool activeAccent: column.modelData.last
                            ? (win.selectedCount > 0 ? row.multiPicked : row.picked)
                            : false
                        readonly property bool ancestorTrail: !column.modelData.last && row.picked
                        readonly property string dropPath: row.modelData.isDir ? row.modelData.path : ""
                        readonly property bool isDropTarget: row.modelData.isDir && (win.dropTargetPath === row.modelData.path || rowDrop.containsDrag)

                        Item { id: colDragProxy; width: 1; height: 1; visible: false }

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            radius: Style.smallRadius
                            color: row.isDropTarget ? Style.dropFill
                                 : row.activeAccent ? theme.accent
                                 : row.ancestorTrail ? Style.selection
                                 : rowPointer.containsMouse ? Style.hover : "transparent"
                            border.width: row.isDropTarget ? 1.5 : 0
                            border.color: theme.accent
                            Behavior on color { ColorAnimation { duration: 90 } }

                            // 1-click multi-select checkbox in active column when multi-selecting or hovered
                            Rectangle {
                                id: colCheck
                                visible: column.modelData.last && (win.selectedCount > 1 || rowPointer.containsMouse)
                                anchors.left: parent.left
                                anchors.leftMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                width: visible ? 16 : 0
                                height: 16
                                radius: 8
                                z: 20
                                color: row.multiPicked
                                       ? (row.activeAccent ? Qt.rgba(theme.accentForeground.r, theme.accentForeground.g, theme.accentForeground.b, 0.25) : theme.accent)
                                       : "transparent"
                                border.width: row.multiPicked ? 0 : 1.5
                                border.color: row.activeAccent ? theme.accentForeground : Style.muted

                                Glyph {
                                    anchors.centerIn: parent
                                    visible: row.multiPicked
                                    name: "check"
                                    size: 10
                                    color: theme.accentForeground
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -5
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        const idx = backend.rowForPath(row.modelData.path);
                                        if (idx >= 0)
                                            win.toggleRowPicked(idx);
                                    }
                                }
                            }

                            // Crisp 20x20 thumbnail or icon.
                            Item {
                                id: rowIconBox
                                anchors.left: colCheck.visible ? colCheck.right : parent.left
                                anchors.leftMargin: colCheck.visible ? 5 : 7
                                anchors.verticalCenter: parent.verticalCenter
                                width: 20
                                height: 20

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 4
                                    color: row.activeAccent ? Qt.rgba(theme.accentForeground.r, theme.accentForeground.g, theme.accentForeground.b, 0.14) : Style.panel
                                    visible: colThumbImg.visible
                                    clip: true

                                    Image {
                                        id: colThumbImg
                                        anchors.fill: parent
                                        source: !row.modelData.isDir && row.modelData.thumb ? row.modelData.thumb : ""
                                        sourceSize.width: 44
                                        sourceSize.height: 44
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        smooth: true
                                        visible: status === Image.Ready && implicitWidth > 0
                                    }
                                }

                                Glyph {
                                    anchors.centerIn: parent
                                    visible: !colThumbImg.visible
                                    name: view.iconFor(row.modelData)
                                    size: 14
                                    color: row.activeAccent ? theme.accentForeground
                                         : row.isDropTarget || row.modelData.isDir ? theme.accent : Style.secondary
                                }
                            }

                            Text {
                                anchors.left: rowIconBox.right
                                anchors.leftMargin: 7
                                anchors.right: trailingItem.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.name
                                font.pixelSize: 12
                                font.weight: row.picked ? Font.DemiBold : Font.Normal
                                color: row.activeAccent ? theme.accentForeground : theme.foreground
                                elide: Text.ElideMiddle
                            }

                            Item {
                                id: trailingItem
                                anchors.right: parent.right
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                width: row.modelData.isDir ? 12 : sizeTxt.implicitWidth
                                height: parent.height

                                Text {
                                    visible: row.modelData.isDir
                                    anchors.centerIn: parent
                                    text: "›"
                                    font.pixelSize: 13
                                    color: row.activeAccent ? theme.accentForeground
                                         : row.picked ? theme.foreground : Style.muted
                                }
                                Text {
                                    id: sizeTxt
                                    visible: !row.modelData.isDir
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    text: row.modelData.sizeText || ""
                                    font.pixelSize: 10
                                    color: row.activeAccent ? theme.accentForeground : Style.muted
                                    opacity: row.activeAccent ? 0.85 : 1
                                }
                            }
                        }

                        MouseArea {
                            id: rowPointer
                            anchors.fill: parent
                            hoverEnabled: true
                            drag.target: colDragProxy
                            drag.threshold: 8
                            preventStealing: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onPressed: mouse => {
                                const dragList = row.multiPicked && win.selectedCount > 1 ? win.pickedPaths() : [row.modelData.path];
                                if (mouse.modifiers & Qt.AltModifier) {
                                    backend.startExternalDrag(win, dragList);
                                    return;
                                }
                                win.beginDrag(dragList.length > 1 ? qsTr("%n files", "", dragList.length) : row.modelData.name,
                                              dragList.length > 1 ? backend.sizeForPaths(dragList)
                                                  : (row.modelData.isDir ? qsTr("Folder") : row.modelData.kind + (row.modelData.sizeText ? " · " + row.modelData.sizeText : "")),
                                              view.iconFor(row.modelData),
                                              row, dragList);
                            }
                            onPositionChanged: mouse => {
                                if (!rowPointer.drag.active)
                                    return;
                                const at = mapToItem(null, mouse.x, mouse.y);
                                win.updateDrag(at.x, at.y);
                            }
                            onReleased: mouse => {
                                win.finishDrag(mouse.modifiers);
                            }
                            onCanceled: {
                                win.endDrag();
                                backend.setDragPaths([]);
                            }
                            onClicked: mouse => {
                                if (!column.modelData.last) {
                                    // Clicking inside an ancestor column:
                                    // - folder -> step into that folder
                                    // - file -> return to that ancestor folder and select the file cleanly!
                                    if (row.modelData.isDir) {
                                        backend.navigate(row.modelData.path);
                                    } else {
                                        win.picked = ({});
                                        backend.navigateAndSelect(column.modelData.path, row.modelData.path);
                                    }
                                    return;
                                }
                                const index = backend.rowForPath(row.modelData.path);
                                if (mouse.button === Qt.RightButton) {
                                    if (index >= 0)
                                        win.openContextMenu(index);
                                    return;
                                }
                                if (index >= 0)
                                    win.pickRow(index, mouse.modifiers);
                                if (row.modelData.isDir && !(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)))
                                    backend.navigate(row.modelData.path);
                            }
                            onDoubleClicked: {
                                if (row.modelData.isDir)
                                    backend.navigate(row.modelData.path);
                                else if (backend.isArchive(row.modelData.path))
                                    win.openArchive(row.modelData.path);
                                else
                                    backend.openPath(row.modelData.path);
                            }
                        }

                        DropArea {
                            id: rowDrop
                            anchors.fill: parent
                            enabled: row.modelData.isDir
                            onEntered: drag => {
                                drag.accept(Qt.MoveAction);
                                win.dropTargetPath = row.modelData.path;
                            }
                            onExited: if (win.dropTargetPath === row.modelData.path)
                                win.dropTargetPath = "";
                            onDropped: drop => {
                                const sources = backend.dropSources(drop.urls);
                                if (sources.length > 0)
                                    backend.movePaths(sources, row.modelData.path);
                            }
                        }
                    }
                }

                readonly property bool colLoading: (column.modelData.last && backend.folderLoading) || backend.isPathLoading(column.modelData.path)

                // Prominent cloud/network loading bar at top of column while fetching.
                Item {
                    visible: column.colLoading
                    anchors.top: colHeader.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 3
                    clip: true
                    z: 20

                    Rectangle {
                        id: loadSlide
                        width: Math.max(48, parent.width * 0.42)
                        height: 3
                        radius: 1.5
                        color: theme.accent
                        x: -width

                        NumberAnimation on x {
                            from: -loadSlide.width
                            to: column.width
                            duration: 950
                            loops: Animation.Infinite
                            running: column.colLoading && view.visible
                            easing.type: Easing.InOutQuad
                        }
                    }
                }

                // Clear centered cloud-loading pill OR calm empty-folder label.
                Rectangle {
                    visible: column.colLoading && column.modelData.rows.length === 0
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 15
                    height: 30
                    width: loadPillRow.implicitWidth + 22
                    radius: Style.chipRadius
                    color: Style.accentSoft
                    border.width: 1
                    border.color: Style.accentHairline

                    Row {
                        id: loadPillRow
                        anchors.centerIn: parent
                        spacing: 7
                        Glyph { anchors.verticalCenter: parent.verticalCenter; name: "cloud"; size: 13; color: theme.accent }
                        Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Loading from cloud…"); font.pixelSize: 11; font.weight: Font.Medium; color: theme.foreground }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 15
                    visible: !column.colLoading && column.modelData.rows.length === 0
                    text: qsTr("Empty")
                    font.pixelSize: 11
                    color: Style.muted
                }

                // Crisp 1px Finder divider — draggable to resize, double-click to reset.
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: colResizeArea.containsMouse || colResizeArea.pressed ? 2 : 1
                    color: colResizeArea.containsMouse || colResizeArea.pressed ? theme.accent : Style.hairline
                    Behavior on color { ColorAnimation { duration: 100 } }
                }

                MouseArea {
                    id: colResizeArea
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    anchors.rightMargin: -4
                    width: 9
                    z: 20
                    hoverEnabled: true
                    cursorShape: Qt.SplitHCursor
                    property real startX: 0
                    property real startW: 0
                    onPressed: mouse => {
                        startX = mapToItem(null, mouse.x, 0).x;
                        startW = column.width;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed)
                            return;
                        const delta = mapToItem(null, mouse.x, 0).x - startX;
                        view.setCustomWidth(column.index, startW + delta);
                    }
                    onDoubleClicked: view.resetCustomWidth(column.index)
                }
            }
        }

        // Subfolder preview column in folder mode (only when there is plenty of room).
        Item {
            id: previewColumn
            visible: view.preview.path !== "" && view.width >= 720
            Layout.fillWidth: true
            Layout.minimumWidth: 130
            Layout.preferredWidth: 220
            Layout.maximumWidth: 280
            Layout.fillHeight: true

            Item {
                id: previewHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 30

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: previewCount.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.preview.name
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Style.secondary
                    elide: Text.ElideMiddle
                }
                Text {
                    id: previewCount
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.preview.rows.length > 0 ? String(view.preview.rows.length) : ""
                    font.pixelSize: 10
                    color: Style.muted
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Style.hairline
                }
            }

            ListView {
                anchors.top: previewHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                topMargin: 5
                bottomMargin: 8
                clip: true
                spacing: 2
                model: view.preview.rows
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Item {
                    id: previewRow
                    required property var modelData
                    width: previewColumn.width
                    height: 30

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        radius: Style.smallRadius
                        color: previewPointer.containsMouse ? Style.hover : "transparent"

                        Glyph {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            name: view.iconFor(previewRow.modelData)
                            size: 13
                            color: previewRow.modelData.isDir ? theme.accent : Style.secondary
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 30
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: previewRow.modelData.name
                            font.pixelSize: 12
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }
                    }
                    MouseArea {
                        id: previewPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.navigate(previewRow.modelData.isDir ? previewRow.modelData.path
                                                                                 : backend.parentFolder(previewRow.modelData.path))
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 15
                visible: view.preview.rows.length === 0
                text: qsTr("Empty")
                font.pixelSize: 11
                color: Style.muted
            }
        }

        // Fill remaining space nicely when no subfolder preview is open.
        Item {
            visible: !(view.preview.path !== "" && view.width >= 720)
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }

    // --------------------------------------------------------- shelf columns
    // Works for Images, Videos, Documents, Downloads, Recents, Apps, Trash and
    // Search: Column 1 = folders/groups, Column 2 = files, Column 3 = preview.
    RowLayout {
        anchors.fill: parent
        spacing: 0
        visible: !view.folderMode && backend.fileCount > 0

        // Column 1: Folders represented in this shelf.
        Item {
            id: groupColumn
            readonly property bool hasCustomWidth: view.customWidths["groups"] !== undefined
            Layout.preferredWidth: hasCustomWidth ? view.columnWidthFor("groups", 210) : Math.min(230, Math.max(170, Math.floor(view.width * 0.26)))
            Layout.fillHeight: true

            Item {
                id: groupHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 30

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Folders")
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Style.secondary
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Style.hairline
                }
            }

            ListView {
                id: groupList
                anchors.top: groupHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                topMargin: 5
                bottomMargin: 8
                clip: true
                spacing: 2
                model: view.groups
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Item {
                    id: grp
                    required property var modelData
                    width: groupList.width
                    height: 30

                    readonly property bool active: view.selectedGroup === grp.modelData.key
                    readonly property string dropPath: grp.modelData.path || ""
                    readonly property bool isDropTarget: dropPath !== "" && (win.dropTargetPath === dropPath || grpDrop.containsDrag)

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        radius: Style.smallRadius
                        color: grp.isDropTarget ? Style.dropFill
                             : grp.active ? Style.selection
                             : grpPointer.containsMouse ? Style.hover : "transparent"
                        border.width: grp.isDropTarget ? 1.5 : 0
                        border.color: theme.accent
                        Behavior on color { ColorAnimation { duration: 90 } }

                        Glyph {
                            id: grpIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            name: grp.modelData.key === "" ? "columns" : "folder"
                            size: 14
                            color: grp.isDropTarget || grp.active ? theme.accent : Style.secondary
                        }
                        Text {
                            anchors.left: grpIcon.right
                            anchors.leftMargin: 8
                            anchors.right: grpCount.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: grp.modelData.name
                            font.pixelSize: 12
                            font.weight: grp.active ? Font.DemiBold : Font.Normal
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }
                        Text {
                            id: grpCount
                            anchors.right: grpChevron.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            text: String(grp.modelData.count)
                            font.pixelSize: 10
                            color: Style.muted
                        }
                        Text {
                            id: grpChevron
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: "›"
                            font.pixelSize: 13
                            color: grp.active ? theme.foreground : Style.muted
                        }
                    }

                    DropArea {
                        id: grpDrop
                        anchors.fill: parent
                        enabled: grp.dropPath !== ""
                        onEntered: drag => {
                            drag.accept(Qt.MoveAction);
                            win.dropTargetPath = grp.dropPath;
                        }
                        onExited: if (win.dropTargetPath === grp.dropPath)
                            win.dropTargetPath = "";
                        onDropped: drop => {
                            const sources = backend.dropSources(drop.urls);
                            if (sources.length > 0)
                                backend.movePaths(sources, grp.dropPath);
                        }
                    }

                    MouseArea {
                        id: grpPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: view.pickGroup(grp.modelData.key)
                    }
                }
            }

            Rectangle {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: grpResizeArea.containsMouse || grpResizeArea.pressed ? 2 : 1
                color: grpResizeArea.containsMouse || grpResizeArea.pressed ? theme.accent : Style.hairline
                Behavior on color { ColorAnimation { duration: 100 } }
            }

            MouseArea {
                id: grpResizeArea
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                anchors.rightMargin: -4
                width: 9
                z: 20
                hoverEnabled: true
                cursorShape: Qt.SplitHCursor
                property real startX: 0
                property real startW: 0
                onPressed: mouse => {
                    startX = mapToItem(null, mouse.x, 0).x;
                    startW = groupColumn.width;
                }
                onPositionChanged: mouse => {
                    if (!pressed)
                        return;
                    view.setCustomWidth("groups", startW + (mapToItem(null, mouse.x, 0).x - startX));
                }
                onDoubleClicked: view.resetCustomWidth("groups")
            }
        }

        // Column 2: Files in the selected folder group.
        Item {
            id: entriesColumn
            Layout.preferredWidth: Math.min(340, Math.max(220, Math.floor(view.width * 0.40)))
            Layout.fillWidth: backend.inspector
            Layout.fillHeight: true

            MouseArea {
                id: shelfBand
                anchors.fill: parent
                anchors.topMargin: 30
                anchors.rightMargin: 14
                z: 15
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
                property real startX: 0
                property real startY: 0
                property real curX: 0
                property real curY: 0
                property bool dragging: false
                property bool additive: false

                function hitShelfRow(mx, my) {
                    if (mx < 10 || mx > width - 10)
                        return false;
                    const contentPosY = my + entriesList.contentY - entriesList.topMargin;
                    if (contentPosY < 0)
                        return false;
                    const idx = Math.floor(contentPosY / 36);
                    return idx >= 0 && idx < view.shelfEntries.length;
                }

                function updateShelfSelection() {
                    const y1 = Math.min(startY, curY);
                    const y2 = Math.max(startY, curY);
                    const baseY = entriesList.topMargin - entriesList.contentY;
                    const rowH = 36;
                    const paths = [];
                    let firstRow = -1;
                    for (let i = 0; i < view.shelfEntries.length; ++i) {
                        const top = baseY + i * rowH;
                        if (top + rowH >= y1 && top <= y2) {
                            paths.push(view.shelfEntries[i].path);
                            if (firstRow < 0)
                                firstRow = view.shelfEntries[i].row;
                        }
                    }
                    win.setPickedPaths(paths, additive);
                    if (firstRow >= 0)
                        backend.select(firstRow);
                    else if (!additive)
                        backend.select(-1);
                }

                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        if (hitShelfRow(mouse.x, mouse.y)) {
                            mouse.accepted = false;
                            return;
                        }
                        view.backgroundContext();
                        return;
                    }
                    if (hitShelfRow(mouse.x, mouse.y) && !(mouse.modifiers & Qt.ShiftModifier)) {
                        mouse.accepted = false;
                        return;
                    }
                    win.closeSearch();
                    startX = mouse.x; startY = mouse.y;
                    curX = mouse.x; curY = mouse.y;
                    dragging = false;
                    additive = (mouse.modifiers & Qt.ControlModifier) !== 0;
                }
                onPositionChanged: mouse => {
                    if (!(mouse.buttons & Qt.LeftButton))
                        return;
                    curX = mouse.x; curY = mouse.y;
                    if (!dragging && (Math.abs(curX - startX) > 4 || Math.abs(curY - startY) > 4))
                        dragging = true;
                    if (dragging)
                        updateShelfSelection();
                }
                onReleased: mouse => {
                    if (mouse.button === Qt.LeftButton && !dragging && !additive) {
                        win.picked = ({});
                        backend.select(-1);
                    }
                    dragging = false;
                }
                onCanceled: dragging = false
            }

            Rectangle {
                visible: shelfBand.dragging
                z: 25
                x: Math.min(shelfBand.startX, shelfBand.curX)
                y: 30 + Math.min(shelfBand.startY, shelfBand.curY)
                width: Math.abs(shelfBand.curX - shelfBand.startX)
                height: Math.abs(shelfBand.curY - shelfBand.startY)
                radius: 4
                color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, theme.light ? 0.16 : 0.22)
                border.width: 1.5
                border.color: theme.accent
            }

            Item {
                id: entriesHeader
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 30

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: entriesCount.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: backend.title
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideRight
                }
                Text {
                    id: entriesCount
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(view.shelfEntries.length)
                    font.pixelSize: 10
                    color: Style.muted
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Style.hairline
                }
            }

            ListView {
                id: entriesList
                anchors.top: entriesHeader.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                topMargin: 5
                bottomMargin: 8
                clip: true
                spacing: 2
                model: view.shelfEntries
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                cacheBuffer: 1200

                Connections {
                    target: backend
                    function onSelectedChanged() {
                        for (let i = 0; i < view.shelfEntries.length; ++i) {
                            if (view.shelfEntries[i].row === backend.selectedIndex) {
                                entriesList.positionViewAtIndex(i, ListView.Contain);
                                break;
                            }
                        }
                    }
                }

                delegate: Item {
                    id: itemRow
                    required property var modelData
                    width: entriesList.width
                    height: 34

                    readonly property bool multiPicked: win.pathIsPicked(itemRow.modelData.path)
                    readonly property bool active: win.selectedCount > 0 ? itemRow.multiPicked : (itemRow.modelData.row === backend.selectedIndex)
                    readonly property string dropPath: itemRow.modelData.isDir ? itemRow.modelData.path : ""
                    readonly property bool isDropTarget: itemRow.modelData.isDir && win.dropTargetPath === itemRow.modelData.path

                    Item { id: shelfDragProxy; width: 1; height: 1; visible: false }

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        radius: Style.smallRadius
                        color: itemRow.isDropTarget ? Style.dropFill
                             : itemRow.active ? theme.accent
                             : itemPointer.containsMouse ? Style.hover : "transparent"
                        border.width: itemRow.isDropTarget ? 1.5 : 0
                        border.color: theme.accent
                        Behavior on color { ColorAnimation { duration: 90 } }

                        Rectangle {
                            id: miniThumb
                            anchors.left: parent.left
                            anchors.leftMargin: 7
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22
                            height: 22
                            radius: 5
                            color: itemRow.active ? Qt.rgba(theme.accentForeground.r, theme.accentForeground.g, theme.accentForeground.b, 0.16) : Style.panel
                            clip: true

                            Image {
                                id: miniImg
                                anchors.fill: parent
                                source: itemRow.modelData.thumb || ""
                                sourceSize.width: 48
                                sourceSize.height: 48
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                smooth: true
                                visible: status === Image.Ready && implicitWidth > 0
                            }
                            Glyph {
                                anchors.centerIn: parent
                                visible: !miniImg.visible
                                name: view.iconFor(itemRow.modelData)
                                size: 13
                                color: itemRow.active ? theme.accentForeground
                                     : itemRow.modelData.isDir ? theme.accent : Style.secondary
                            }
                        }

                        Text {
                            anchors.left: miniThumb.right
                            anchors.leftMargin: 9
                            anchors.right: itemSize.left
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: itemRow.modelData.name
                            font.pixelSize: 12
                            font.weight: itemRow.active ? Font.DemiBold : Font.Normal
                            color: itemRow.active ? theme.accentForeground : theme.foreground
                            elide: Text.ElideMiddle
                        }

                        Text {
                            id: itemSize
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: itemRow.modelData.sizeText || ""
                            font.pixelSize: 10
                            color: itemRow.active ? theme.accentForeground : Style.muted
                            opacity: itemRow.active ? 0.85 : 1
                        }
                    }

                    MouseArea {
                        id: itemPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        drag.target: itemRow.modelData.isApp ? null : shelfDragProxy
                        drag.threshold: 8
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onPressed: mouse => {
                            if (itemRow.modelData.isApp)
                                return;
                            const dragList = itemRow.multiPicked && win.selectedCount > 1 ? win.pickedPaths() : [itemRow.modelData.path];
                            if (mouse.modifiers & Qt.AltModifier) {
                                backend.startExternalDrag(win, dragList);
                                return;
                            }
                            win.beginDrag(dragList.length > 1 ? qsTr("%n files", "", dragList.length) : itemRow.modelData.name,
                                          dragList.length > 1 ? backend.sizeForPaths(dragList) : (itemRow.modelData.kind + (itemRow.modelData.sizeText ? " · " + itemRow.modelData.sizeText : "")),
                                          view.iconFor(itemRow.modelData),
                                          itemRow, dragList);
                        }
                        onPositionChanged: mouse => {
                            if (!itemPointer.drag.active)
                                return;
                            const at = mapToItem(null, mouse.x, mouse.y);
                            win.updateDrag(at.x, at.y);
                        }
                        onReleased: mouse => {
                            win.finishDrag(mouse.modifiers);
                        }
                        onCanceled: {
                            win.endDrag();
                            backend.setDragPaths([]);
                        }
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                win.openContextMenu(itemRow.modelData.row);
                                return;
                            }
                            win.pickRow(itemRow.modelData.row, mouse.modifiers);
                        }
                        onDoubleClicked: {
                            if (backend.isArchive(itemRow.modelData.path))
                                win.openArchive(itemRow.modelData.path);
                            else
                                backend.open(itemRow.modelData.row);
                        }
                    }
                }
            }

            Rectangle {
                visible: !backend.inspector
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right
                width: 1
                color: Style.hairline
            }
        }

        // Column 3: Inline Finder-style preview when the Inspector panel is closed.
        Item {
            visible: !backend.inspector && backend.current && backend.current.name !== undefined
            Layout.fillWidth: true
            Layout.minimumWidth: 220
            Layout.fillHeight: true

            Flickable {
                anchors.fill: parent
                anchors.margins: 20
                clip: true
                contentHeight: inlinePreview.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: inlinePreview
                    width: parent.width
                    spacing: 14

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(220, Math.max(140, Math.round(inlinePreview.width * 0.72)))
                        radius: Style.radius
                        color: Style.panel
                        border.width: 1
                        border.color: Style.border
                        clip: true

                        Image {
                            id: colPrevImg
                            anchors.fill: parent
                            anchors.margins: 8
                            source: (backend.current && backend.current.thumb) ? backend.current.thumb : ""
                            sourceSize.width: 600
                            sourceSize.height: 600
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Glyph {
                            anchors.centerIn: parent
                            visible: !colPrevImg.visible
                            name: backend.current && backend.current.isDir ? "folder"
                                : backend.current && backend.current.isApp ? "apps"
                                : backend.current && backend.current.preview === "image" ? "images"
                                : backend.current && backend.current.preview === "video" ? "videos"
                                : backend.current && backend.current.preview === "audio" ? "music" : "documents"
                            size: 46
                            color: Style.secondary
                            opacity: 0.75
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: (backend.current && backend.current.name) ? backend.current.name : ""
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: theme.foreground
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: [backend.current ? backend.current.kind : "", backend.current ? backend.current.sizeText : ""]
                            .filter(function (part) { return part; }).join(" · ")
                        font.pixelSize: 11
                        color: Style.secondary
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: Style.controlRadius
                            color: openColHover.containsMouse ? Qt.lighter(theme.accent, 1.06) : theme.accent

                            Text {
                                anchors.centerIn: parent
                                text: qsTr("Open")
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: theme.accentForeground
                            }
                            MouseArea {
                                id: openColHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.open(backend.selectedIndex)
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: Style.controlRadius
                            color: revealColHover.containsMouse ? Style.controlHover : Style.control
                            border.width: 1
                            border.color: Style.border

                            Text {
                                anchors.centerIn: parent
                                text: qsTr("Show in folder")
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: theme.foreground
                            }
                            MouseArea {
                                id: revealColHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.reveal(backend.selectedIndex)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Style.hairline
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: backend.current && backend.current.modifiedText !== undefined && backend.current.modifiedText !== ""
                        text: qsTr("Changed") + "  " + (backend.current && backend.current.modifiedText ? backend.current.modifiedText : "")
                        font.pixelSize: 11
                        color: Style.secondary
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: backend.current && backend.current.folder !== undefined && backend.current.folder !== ""
                        text: (backend.current && backend.current.folder) ? backend.current.folder : ""
                        font.pixelSize: 10
                        color: Style.muted
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    }
                }
            }
        }
    }

    // Empty state when a shelf/search has no matching files.
    Column {
        anchors.centerIn: parent
        spacing: 10
        visible: !view.folderMode && backend.fileCount === 0

        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            name: backend.query !== "" ? "search" : "folder"
            size: 34
            color: Style.secondary
            opacity: 0.7
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: backend.query !== "" ? qsTr("Nothing matches “%1”").arg(backend.query) : qsTr("This shelf is empty")
            font.pixelSize: 15
            color: theme.foreground
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: backend.query !== "" ? qsTr("Try fewer words, or a kind of file") : qsTr("Files of this kind appear here as soon as they arrive")
            font.pixelSize: 12
            color: Style.secondary
        }
    }
}
