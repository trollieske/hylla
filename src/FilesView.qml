import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "style"

// Everything in the section, as big cards or as lines. One property decides
// which, so the two never disagree, and the current row is the backend's, so
// the keyboard, the inspector and the actions on it always mean the same file.
Item {
    id: view

    property var picked: ({})
    // A right-click that isn't on a file is still a right-click in a folder.
    signal backgroundContext()
    signal activate(int row)
    signal pick(int row, int modifiers)
    signal context(int row)

    readonly property int columns: Math.max(1, Math.floor((width - 48) / (backend.cardSize + 12)))

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: view.backgroundContext()
    }

    // Dropping on the empty space of a folder moves things into it.
    DropArea {
        anchors.fill: parent
        enabled: backend.section === "folder"
        onEntered: drag => drag.accept(Qt.MoveAction)
        onDropped: drop => {
            if (drop.hasUrls)
                backend.movePaths(backend.localPaths(drop.urls), backend.folder);
        }

        // Nothing is painted over the whole view while a drag passes through
        // it: only the folder it is over says anything, by lighting up.
        Rectangle {
            anchors.fill: parent
            radius: theme.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.35)
            visible: parent.containsDrag
            z: -1
        }
    }

    GridView {
        id: grid
        objectName: "grid"
        anchors.fill: parent
        visible: backend.layout === "grid"
        // A shelf arrives rather than appearing: the first few rows fade in,
        // and everything after a filter slides into place. Off for very large
        // folders, where the animation would cost more than it gives.
        add: Transition {
            // Not while a search is narrowing the list: a reset mid-animation
            // is what makes a delegate lose its index.
            enabled: backend.query === "" && backend.fileCount < 400
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 170; easing.type: Easing.OutCubic }
            NumberAnimation { property: "y"; from: 12; duration: 200; easing.type: Easing.OutCubic }
        }
        displaced: Transition {
            enabled: backend.query === "" && backend.fileCount < 400
            NumberAnimation { properties: "x,y"; duration: 170; easing.type: Easing.OutCubic }
        }
        flickDeceleration: 1500
        maximumFlickVelocity: 2800
        clip: true
        cellWidth: Math.floor((width - 48) / view.columns)
        cellHeight: backend.cardSize + 60
        leftMargin: 24
        rightMargin: 24
        topMargin: 4
        bottomMargin: 24
        model: backend.files
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: Item {
            id: cell
            required property int entryRow
            required property string name
            required property string thumb
            required property string kind
            required property string sizeText
            required property string preview
            required property bool isDir
            required property string path

            width: grid.cellWidth
            height: grid.cellHeight

            FileCard {
                anchors.horizontalCenter: parent.horizontalCenter
                edge: Math.min(backend.cardSize, cell.width - 8)
                entryRow: cell.entryRow
                name: cell.name
                path: cell.path
                thumb: cell.thumb
                kind: cell.kind
                sizeText: cell.sizeText
                preview: cell.preview
                isDir: cell.isDir
                current: cell.entryRow === backend.selectedIndex
                picked: view.picked[cell.path] === true
                opacity: backend.clipboardCut && backend.clipboardPaths.indexOf(cell.path) >= 0 ? 0.45 : 1
                dragUrls: view.picked[cell.path] === true ? Object.keys(view.picked) : [cell.path]
                onClicked: modifiers => {
                    grid.currentIndex = cell.entryRow;
                    view.pick(cell.entryRow, modifiers);
                }
                onActivated: view.activate(cell.entryRow)
                onContextAsked: {
                    grid.currentIndex = cell.entryRow;
                    view.context(cell.entryRow);
                }
            }
        }

        // The keyboard moves the grid natively; the backend follows it.
        onCurrentIndexChanged: if (currentIndex >= 0 && currentIndex !== backend.selectedIndex) backend.select(currentIndex)
        onCountChanged: if (currentIndex >= count) currentIndex = Math.max(0, count - 1)

        Connections {
            target: backend
            function onSelectedChanged() {
                if (grid.currentIndex !== backend.selectedIndex)
                    grid.currentIndex = backend.selectedIndex;
            }
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: 30
        visible: backend.layout === "list"
        add: Transition {
            // Not while a search is narrowing the list: a reset mid-animation
            // is what makes a delegate lose its index.
            enabled: backend.query === "" && backend.fileCount < 400
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150 }
        }
        displaced: Transition {
            enabled: backend.fileCount < 400
            NumberAnimation { properties: "x,y"; duration: 150; easing.type: Easing.OutCubic }
        }
        flickDeceleration: 1500
        maximumFlickVelocity: 2800
        clip: true
        model: backend.files
        topMargin: 4
        bottomMargin: 24
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        delegate: FileRow {
            width: list.width
            current: entryRow === backend.selectedIndex
            picked: view.picked[path] === true
            opacity: backend.clipboardCut && backend.clipboardPaths.indexOf(path) >= 0 ? 0.45 : 1
            dragUrls: view.picked[path] === true ? Object.keys(view.picked) : [path]
            onClicked: modifiers => {
                list.currentIndex = entryRow;
                view.pick(entryRow, modifiers);
            }
            onActivated: view.activate(entryRow)
            onContextAsked: {
                list.currentIndex = entryRow;
                view.context(entryRow);
            }
        }

        onCurrentIndexChanged: if (currentIndex >= 0 && currentIndex !== backend.selectedIndex) backend.select(currentIndex)
        onCountChanged: if (currentIndex >= count) currentIndex = Math.max(0, count - 1)

        Connections {
            target: backend
            function onSelectedChanged() {
                if (list.currentIndex !== backend.selectedIndex)
                    list.currentIndex = backend.selectedIndex;
            }
        }
    }

    // The list's columns, named, sortable, resizable, and hideable. The widths
    // are the ones the rows use, so the words sit over the values.
    Rectangle {
        id: headers
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: backend.layout === "list" ? 30 : 0
        visible: height > 0
        color: "transparent"

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 24
            anchors.rightMargin: 20
            spacing: 12

            Item { Layout.preferredWidth: 36 }

            Repeater {
                model: [
                    { key: "name", label: qsTr("Name") },
                    { key: "folder", label: qsTr("Folder") },
                    { key: "kind", label: qsTr("Kind") },
                    { key: "size", label: qsTr("Size") },
                    { key: "date", label: qsTr("Date") }
                ]

                delegate: Item {
                    id: header
                    required property var modelData

                    readonly property bool isName: header.modelData.key === "name"
                    readonly property bool hidden: backend.hiddenColumns.indexOf(header.modelData.key) >= 0
                    readonly property int columnWidth: isName ? 100 : backend.columnWidths[header.modelData.key]

                    Layout.fillWidth: header.isName
                    Layout.preferredWidth: header.isName ? 100 : header.columnWidth
                    Layout.fillHeight: true
                    visible: !header.hidden && (header.modelData.key !== "folder" || list.width > 560)
                             && (header.modelData.key !== "date" || list.width > 640)

                    Text {
                        id: headerLabel
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: header.modelData.key === "size" || header.modelData.key === "date" ? parent.right : undefined
                        anchors.left: header.modelData.key === "size" || header.modelData.key === "date" ? undefined : parent.left
                        text: header.modelData.label + (backend.sortKey === header.modelData.key ? (backend.sortDescending ? " ↓" : " ↑") : "")
                        font.pixelSize: 10
                        font.letterSpacing: 0.5
                        color: backend.sortKey === header.modelData.key ? theme.foreground : Style.muted
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.rightMargin: header.isName ? 0 : 8
                        cursorShape: Qt.PointingHandCursor
                        enabled: header.modelData.key !== "folder"
                        onClicked: backend.setSort(header.modelData.key)
                    }

                    // The edge of a column, dragged: the width of this column
                    // and of the values under it, both at once.
                    MouseArea {
                        visible: !header.isName
                        width: 10
                        height: parent.height
                        anchors.right: parent.right
                        cursorShape: Qt.SplitHCursor
                        property real pressX: 0
                        property int pressWidth: 0
                        onPressed: mouse => {
                            pressX = mapToItem(null, mouse.x, 0).x;
                            pressWidth = header.columnWidth;
                        }
                        onPositionChanged: mouse => {
                            if (!pressed)
                                return;
                            backend.setColumnWidth(header.modelData.key,
                                                   pressWidth + Math.round(mapToItem(null, mouse.x, 0).x - pressX));
                        }
                    }
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: columnsMenu.popup()
        }
    }

    AppMenu {
        id: columnsMenu

        Repeater {
            model: [
                { key: "folder", label: qsTr("Folder") },
                { key: "kind", label: qsTr("Kind") },
                { key: "size", label: qsTr("Size") },
                { key: "date", label: qsTr("Date") }
            ]

            AppMenuItem {
                required property var modelData
                text: modelData.label
                checkable: true
                checked: backend.hiddenColumns.indexOf(modelData.key) < 0
                onTriggered: backend.toggleColumn(modelData.key)
            }
        }
    }

    // A section with nothing in it says so, and says what to do about it.
    Column {
        objectName: "emptyState"
        anchors.centerIn: parent
        spacing: 12
        visible: backend.fileCount === 0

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
