import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// Finder-style column browser:
// - Inside a folder: walks the directory tree (parents -> current -> subfolder
//   contents or file preview).
// - Inside any shelf or search: groups by folder in column 1, lists the files
//   in column 2, and shows a crisp inline preview in column 3.
Item {
    id: view
    clip: true

    readonly property bool folderMode: backend.section === "folder"

    // Folder-tree columns.
    property var columns: []
    property var preview: ({ path: "", name: "", rows: [] })

    // Shelf / search columns.
    property var groups: []
    property string selectedGroup: ""
    property var shelfEntries: []

    function rebuild() {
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

    function updatePreview() {
        const current = backend.current || ({});
        const picked = current.path || "";
        if (current.isDir === true && picked !== "") {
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

                Layout.fillWidth: true
                Layout.minimumWidth: 130
                Layout.preferredWidth: 230
                Layout.maximumWidth: 280
                Layout.fillHeight: true

                // Subtle highlight when dropping onto empty space of a column.
                Rectangle {
                    anchors.fill: parent
                    color: column.isColumnDrop ? Style.dropFill : "transparent"
                    border.width: column.isColumnDrop ? 1.5 : 0
                    border.color: theme.accent
                    Behavior on color { ColorAnimation { duration: 100 } }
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
                    topMargin: 4
                    bottomMargin: 8
                    clip: true
                    spacing: 1
                    model: column.modelData.rows
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    cacheBuffer: 1200

                    delegate: Item {
                        id: row
                        required property var modelData

                        width: columnList.width
                        height: 30
                        readonly property bool picked: row.modelData.path === column.leadsTo
                        readonly property string dropPath: row.modelData.isDir ? row.modelData.path : ""
                        readonly property bool isDropTarget: row.modelData.isDir && (win.dropTargetPath === row.modelData.path || rowDrop.containsDrag)

                        Item { id: colDragProxy; width: 1; height: 1; visible: false }

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            radius: Style.smallRadius
                            color: row.isDropTarget ? Style.dropFill
                                 : row.picked ? Style.selection
                                 : rowPointer.containsMouse ? Style.hover : "transparent"
                            border.width: row.isDropTarget ? 1.5 : 0
                            border.color: theme.accent
                            Behavior on color { ColorAnimation { duration: 90 } }

                            Glyph {
                                id: rowIcon
                                anchors.left: parent.left
                                anchors.leftMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                name: view.iconFor(row.modelData)
                                size: 14
                                color: row.isDropTarget || row.modelData.isDir ? theme.accent : Style.secondary
                            }

                            Text {
                                anchors.left: rowIcon.right
                                anchors.leftMargin: 8
                                anchors.right: trailingItem.left
                                anchors.rightMargin: 6
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.name
                                font.pixelSize: 12
                                font.weight: row.picked ? Font.DemiBold : Font.Normal
                                color: theme.foreground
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
                                    color: row.picked ? theme.foreground : Style.muted
                                }
                                Text {
                                    id: sizeTxt
                                    visible: !row.modelData.isDir
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.right: parent.right
                                    text: row.modelData.sizeText || ""
                                    font.pixelSize: 10
                                    color: Style.muted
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
                            onPressed: {
                                win.beginDrag(row.modelData.name,
                                              row.modelData.isDir ? qsTr("Folder") : row.modelData.kind + (row.modelData.sizeText ? " · " + row.modelData.sizeText : ""),
                                              view.iconFor(row.modelData),
                                              row, [row.modelData.path]);
                            }
                            onPositionChanged: mouse => {
                                if (!rowPointer.drag.active)
                                    return;
                                win.dragActive = true;
                                const at = mapToItem(null, mouse.x, mouse.y);
                                win.dragGhostItem.x = at.x + 16;
                                win.dragGhostItem.y = at.y + 14;
                                win.dropTargetPath = backend.dropTargetAt(win, at.x, at.y);
                            }
                            onReleased: mouse => {
                                win.finishDrag(mouse.modifiers);
                            }
                            onCanceled: {
                                win.endDrag();
                                backend.setDragPaths([]);
                            }
                            onClicked: mouse => {
                                const index = backend.rowForPath(row.modelData.path);
                                if (index >= 0)
                                    backend.select(index);
                                if (mouse.button === Qt.RightButton) {
                                    if (index >= 0)
                                        win.openContextMenu(index);
                                    return;
                                }
                                if (row.modelData.isDir)
                                    backend.navigate(row.modelData.path);
                            }
                            onDoubleClicked: {
                                if (row.modelData.isDir)
                                    backend.navigate(row.modelData.path);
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

                // Crisp 1px Finder divider between columns.
                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: Style.hairline
                }
            }
        }

        // Subfolder preview column in folder mode.
        Item {
            id: previewColumn
            visible: view.preview.path !== "" && view.width >= 520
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
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: view.preview.name
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Style.secondary
                    elide: Text.ElideMiddle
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
                topMargin: 4
                bottomMargin: 8
                clip: true
                spacing: 1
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
        }

        // Fill remaining space nicely when no subfolder preview is open.
        Item {
            visible: view.preview.path === ""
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
            Layout.preferredWidth: Math.min(230, Math.max(170, Math.floor(view.width * 0.25)))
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
                topMargin: 4
                bottomMargin: 8
                clip: true
                spacing: 1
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
                width: 1
                color: Style.hairline
            }
        }

        // Column 2: Files in the selected folder group.
        Item {
            id: entriesColumn
            Layout.preferredWidth: Math.min(340, Math.max(220, Math.floor(view.width * 0.38)))
            Layout.fillWidth: backend.inspector
            Layout.fillHeight: true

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
                topMargin: 4
                bottomMargin: 8
                clip: true
                spacing: 1
                model: view.shelfEntries
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                cacheBuffer: 1200

                delegate: Item {
                    id: itemRow
                    required property var modelData
                    width: entriesList.width
                    height: 34

                    readonly property bool active: itemRow.modelData.row === backend.selectedIndex
                    readonly property string dropPath: itemRow.modelData.isDir ? itemRow.modelData.path : ""
                    readonly property bool isDropTarget: itemRow.modelData.isDir && win.dropTargetPath === itemRow.modelData.path

                    Item { id: shelfDragProxy; width: 1; height: 1; visible: false }

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        radius: Style.smallRadius
                        color: itemRow.isDropTarget ? Style.dropFill
                             : itemRow.active ? Style.selection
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
                            color: Style.panel
                            clip: true

                            Image {
                                id: miniImg
                                anchors.fill: parent
                                source: itemRow.modelData.thumb || ""
                                sourceSize.width: 48
                                sourceSize.height: 48
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: status === Image.Ready
                            }
                            Glyph {
                                anchors.centerIn: parent
                                visible: !miniImg.visible
                                name: view.iconFor(itemRow.modelData)
                                size: 13
                                color: itemRow.modelData.isDir ? theme.accent : Style.secondary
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
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }

                        Text {
                            id: itemSize
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: itemRow.modelData.sizeText || ""
                            font.pixelSize: 10
                            color: Style.muted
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
                        onPressed: {
                            if (itemRow.modelData.isApp)
                                return;
                            win.beginDrag(itemRow.modelData.name,
                                          itemRow.modelData.kind + (itemRow.modelData.sizeText ? " · " + itemRow.modelData.sizeText : ""),
                                          view.iconFor(itemRow.modelData),
                                          itemRow, [itemRow.modelData.path]);
                        }
                        onPositionChanged: mouse => {
                            if (!itemPointer.drag.active)
                                return;
                            win.dragActive = true;
                            const at = mapToItem(null, mouse.x, mouse.y);
                            win.dragGhostItem.x = at.x + 16;
                            win.dragGhostItem.y = at.y + 14;
                            win.dropTargetPath = backend.dropTargetAt(win, at.x, at.y);
                        }
                        onReleased: mouse => {
                            win.finishDrag(mouse.modifiers);
                        }
                        onCanceled: {
                            win.endDrag();
                            backend.setDragPaths([]);
                        }
                        onClicked: mouse => {
                            backend.select(itemRow.modelData.row);
                            if (mouse.button === Qt.RightButton)
                                win.openContextMenu(itemRow.modelData.row);
                        }
                        onDoubleClicked: backend.open(itemRow.modelData.row)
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
