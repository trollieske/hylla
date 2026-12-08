import QtQuick
import QtQuick.Controls
import "style"

// Everything in the section, as big cards or as lines. One property decides
// which, so the two never disagree, and the current row is the backend's, so
// the keyboard, the inspector and the actions on it always mean the same file.
Item {
    id: view

    property var picked: ({})
    signal activate(int row)
    signal pick(int row, int modifiers)
    signal context(int row)

    readonly property int columns: Math.max(1, Math.floor((width - 48) / (backend.cardSize + 12)))

    GridView {
        id: grid
        objectName: "grid"
        anchors.fill: parent
        visible: backend.layout === "grid"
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
        visible: backend.layout === "list"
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

        Connections {
            target: backend
            function onSelectedChanged() {
                if (list.currentIndex !== backend.selectedIndex)
                    list.currentIndex = backend.selectedIndex;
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
