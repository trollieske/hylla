import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "style"

// One file as a crisp Finder-style row: rounded thumbnail tile, filename,
// location, kind, size and date, aligned with the column headers above.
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
    property real edge: 34
    property bool current: false
    property bool picked: false

    signal activated()
    signal clicked(int modifiers)
    signal contextAsked()

    height: 46

    readonly property color panel: Style.panel
    readonly property bool hasThumb: thumb !== ""
    readonly property bool isHighlighted: win.selectedCount > 0 ? row.picked : row.current
    readonly property bool isDropTarget: row.isDir && (win.dropTargetPath === row.path || rowDrop.containsDrag)

    Drag.active: pointer.drag.active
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
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 1
        anchors.bottomMargin: 1
        radius: Style.controlRadius
        color: row.isDropTarget ? Style.dropFill
             : row.isHighlighted ? Style.selection
             : hover.hovered ? Style.hover : "transparent"
        border.width: row.isDropTarget ? 1.5 : 0
        border.color: theme.accent
        Behavior on color { ColorAnimation { duration: 100 } }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 22
        anchors.rightMargin: 24
        spacing: 12

        // Clean 1-click multi-select checkbox (visible when multi-selecting or hovered)
        Item {
            visible: win.selectedCount > 1 || hover.hovered || row.picked
            Layout.preferredWidth: visible ? 18 : 0
            Layout.preferredHeight: 18
            z: 10

            Rectangle {
                anchors.centerIn: parent
                width: 17; height: 17; radius: 8.5
                color: row.picked ? theme.accent : "transparent"
                border.width: row.picked ? 0 : 1.5
                border.color: rowChkMouse.containsMouse ? theme.accent : Style.muted

                Glyph {
                    anchors.centerIn: parent
                    visible: row.picked
                    name: "check"
                    size: 11
                    color: theme.accentForeground
                }
            }
            MouseArea {
                id: rowChkMouse
                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: win.toggleRowPicked(row.entryRow)
            }
        }

        Item {
            Layout.preferredWidth: row.edge
            Layout.preferredHeight: row.edge

            Rectangle {
                anchors.fill: parent
                radius: Style.smallRadius
                color: row.panel
                border.width: 1
                border.color: Style.border
                clip: true

                Image {
                    id: picture
                    anchors.fill: parent
                    anchors.margins: 2
                    source: row.hasThumb ? row.thumb : ""
                    sourceSize.width: 96
                    sourceSize.height: 96
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    visible: status === Image.Ready && implicitWidth > 0
                }

                Glyph {
                    anchors.centerIn: parent
                    visible: !picture.visible
                    name: row.isDir ? "folder" : row.isApp ? "apps" : row.preview === "audio" ? "music" : row.preview === "video" ? "videos" : row.preview === "image" ? "images" : "documents"
                    size: 17
                    color: row.isDir ? theme.accent : Style.secondary
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.preferredWidth: 100
            visible: win.renameRow !== row.entryRow
            text: row.name
            elide: Text.ElideMiddle
            font.pixelSize: 13
            font.weight: row.isHighlighted ? Font.DemiBold : Font.Normal
            color: theme.foreground
        }

        TextField {
            id: renameField
            Layout.fillWidth: true
            Layout.preferredWidth: 100
            visible: win.renameRow === row.entryRow
            text: row.name
            font.pixelSize: 12
            color: theme.foreground
            padding: 3
            selectByMouse: true
            background: Rectangle {
                color: Style.selection
                border.width: 1.5
                border.color: theme.accent
                radius: Style.smallRadius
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
            if (sources.length > 0)
                backend.movePaths(sources, row.path);
        }
    }

    HoverHandler { id: hover }

    MouseArea {
        id: pointer
        anchors.fill: parent
        drag.target: dragProxy
        drag.threshold: 8
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => {
            if (mouse.modifiers & Qt.AltModifier) {
                backend.startExternalDrag(win, dragUrls);
                return;
            }
            win.beginDrag(row.picked && Object.keys(win.picked).length > 1
                              ? qsTr("%n files", "", Object.keys(win.picked).length)
                              : row.name,
                          row.isDir ? qsTr("Folder") : row.kind + (row.sizeText ? " · " + row.sizeText : ""),
                          row.isDir ? "folder"
                              : row.preview === "image" ? "images"
                              : row.preview === "video" ? "videos"
                              : row.preview === "audio" ? "music" : "documents",
                          row, dragUrls);
        }
        onPositionChanged: mouse => {
            if (!pointer.drag.active)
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
                row.contextAsked();
            } else {
                row.clicked(mouse.modifiers);
            }
        }
        onDoubleClicked: row.activated()
    }
}
