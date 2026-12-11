import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "style"

// One file as a line: a small picture, the name, where it is, what kind it is,
// how big it is and when it changed. The columns line up down the whole list.
Item {
    id: row

    required property int entryRow
    required property string name
    required property string path
    required property string thumb
    required property string kind
    required property string sizeText
    required property string dateText
    required property string folderName
    required property string preview
    required property bool isDir

    readonly property string dropPath: isDir ? path : ""
    required property bool isApp

    property var dragUrls: [path]
    readonly property var dragFileUrls: dragUrls.map(function (one) { return backend.urlFor(one); })
    property real edge: 36
    property bool current: false
    property bool picked: false

    signal activated()
    signal clicked(int modifiers)
    signal contextAsked()

    height: 50

    readonly property color panel: Style.panel
    readonly property bool hasThumb: thumb !== ""

    Drag.active: pointer.drag.active
    // Internal, so the gesture stays ours: the card under the pointer keeps
    // following it, and the folders in this window are the ones that take it.
    Drag.dragType: Drag.Internal
    Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
    Drag.mimeData: ({ "text/uri-list": row.dragFileUrls })
    Drag.hotSpot.x: 60
    Drag.hotSpot.y: height / 2


    Item {
        id: dragProxy
        width: 1
        height: 1
        visible: false
    }

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        radius: Math.min(6, theme.radius)
        color: row.current || row.picked ? theme.colors.selection
             : hover.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.05) : "transparent"
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 20
        spacing: 12

        Item {
            Layout.preferredWidth: row.edge
            Layout.preferredHeight: row.edge

            Rectangle {
                anchors.fill: parent
                radius: Math.min(4, theme.radius)
                color: row.panel
            }

            Image {
                id: picture
                anchors.fill: parent
                source: row.hasThumb ? row.thumb : ""
                sourceSize.width: 96
                sourceSize.height: 96
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready
            }

            Glyph {
                anchors.centerIn: parent
                visible: !picture.visible
                name: row.isDir ? "folder" : row.preview === "audio" ? "music" : row.preview === "video" ? "videos" : row.preview === "image" ? "images" : "documents"
                size: 18
                color: Style.secondary
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.preferredWidth: 100
            visible: win.renameRow !== row.entryRow
            text: row.name
            elide: Text.ElideMiddle
            font.pixelSize: 13
            font.weight: row.current ? Font.DemiBold : Font.Normal
            color: row.current ? theme.foreground : theme.foreground
        }

        TextField {
            id: renameField
            Layout.fillWidth: true
            Layout.preferredWidth: 100
            visible: win.renameRow === row.entryRow
            text: row.name
            font.pixelSize: 12
            color: theme.foreground
            padding: 2
            selectByMouse: true
            background: Rectangle {
                color: theme.colors.selection
                border.width: 1
                border.color: theme.accent
                radius: Math.min(4, theme.radius)
            }
            onVisibleChanged: if (visible) {
                forceActiveFocus();
                selectAll();
            }
            onAccepted: {
                backend.renamePath(row.path, text);
                win.renameRow = -1;
            }
            Keys.onEscapePressed: win.renameRow = -1
            Keys.onTabPressed: win.renameRow = -1
        }

        Text {
            Layout.preferredWidth: backend.columnWidths.folder
            text: row.folderName
            elide: Text.ElideMiddle
            font.pixelSize: 11
            color: Style.secondary
            visible: row.width > 560 && !row.isApp && backend.hiddenColumns.indexOf("folder") < 0
        }

        Text {
            Layout.preferredWidth: backend.columnWidths.kind
            visible: backend.hiddenColumns.indexOf("kind") < 0
            text: row.kind
            elide: Text.ElideRight
            font.pixelSize: 11
            color: Style.secondary
        }

        Text {
            Layout.preferredWidth: backend.columnWidths.size
            horizontalAlignment: Text.AlignRight
            text: row.sizeText
            visible: row.sizeText !== "" && backend.hiddenColumns.indexOf("size") < 0
            font.pixelSize: 11
            color: Style.secondary
        }

        Text {
            Layout.preferredWidth: backend.columnWidths.date
            horizontalAlignment: Text.AlignRight
            text: row.dateText
            visible: row.width > 640 && !row.isApp && backend.hiddenColumns.indexOf("date") < 0
            font.pixelSize: 11
            color: Style.secondary
        }
    }

    DropArea {
        id: rowDrop
        anchors.fill: parent
        enabled: row.isDir
        onEntered: drag => {
            drag.accept(Qt.MoveAction);
            if (row.isDir)
                win.dropTargetPath = row.path;
        }
        onExited: if (win.dropTargetPath === row.path)
            win.dropTargetPath = "";
        onDropped: drop => {
            const sources = backend.dropSources(drop.urls);
            if (!sources.isEmpty())
                backend.movePaths(sources, row.path);
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: Math.min(6, theme.radius)
        color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.20)
        border.width: 2
        border.color: theme.accent
        visible: row.isDir && win.dropTargetPath === row.path
        z: 5
    }

    HoverHandler { id: hover }

    MouseArea {
        id: pointer
        anchors.fill: parent
        // A tiny proxy is the drag's target — it only makes drag.active true.
        // The ghost itself is placed by hand, so it follows the pointer no
        // matter what the platform does with the gesture.
        drag.target: dragProxy
        drag.threshold: 8
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onPressed: win.beginDrag(row.picked ? qsTr("%n files", "", Object.keys(win.picked).length) : row.name,
                                 row.isDir ? qsTr("Folder") : row.kind + " · " + row.sizeText,
                                 row.isDir ? "folder"
                                     : row.preview === "image" ? "images"
                                     : row.preview === "video" ? "videos"
                                     : row.preview === "audio" ? "music" : "documents",
                                 row, dragUrls)
        onPositionChanged: mouse => {
            if (!pointer.drag.active)
                return;
            win.dragActive = true;
            // Beside the pointer, never under it: a card under the pointer is
            // what stopped the folder it was over from lighting up.
            const at = mapToItem(null, mouse.x, mouse.y);
            win.dragGhostItem.x = at.x + 16;
            win.dragGhostItem.y = at.y + 14;
            win.dropTargetPath = backend.dropTargetAt(win, at.x, at.y);
        }
        onReleased: {
            win.endDrag();
            backend.setDragPaths([]);
        }
        onCanceled: {
            win.endDrag();
            backend.setDragPaths([]);
        }
        onClicked: mouse => {
            row.clicked(mouse.modifiers)
            if (mouse.button === Qt.RightButton)
                row.contextAsked()
        }
        onDoubleClicked: row.activated()
    }
}
