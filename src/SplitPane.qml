import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// Secondary folder pane for side-by-side organizing (Ctrl+Alt+N): drag files
// effortlessly between the main view and a second folder without juggling two
// windows.
Rectangle {
    id: pane

    property string folderPath: backend.homePath
    property var rows: []
    property string selectedPath: ""

    signal closeAsked()

    readonly property string dropPath: folderPath
    readonly property bool isPaneDrop: win.dropTargetPath === pane.folderPath || paneDrop.containsDrag

    color: theme.background
    implicitWidth: 320

    function openFolder(path) {
        if (!path || path === "")
            return;
        folderPath = path;
        selectedPath = "";
        refresh();
    }

    function refresh() {
        if (!pane.visible)
            return;
        rows = backend.listing(folderPath);
    }

    function iconFor(item) {
        if (item.isDir)
            return "folder";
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
        function onIndexChanged() { pane.refresh(); }
        function onShowHiddenChanged() { pane.refresh(); }
    }

    onVisibleChanged: if (visible) refresh()
    Component.onCompleted: refresh()

    // Left 1px hairline separator.
    Rectangle {
        width: 1
        height: parent.height
        color: Style.hairline
        z: 5
    }

    // Highlight border when dragging files onto this pane's folder.
    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: Style.controlRadius
        color: Style.dropFill
        border.width: 2
        border.color: theme.accent
        visible: pane.isPaneDrop
        z: 10
    }

    DropArea {
        id: paneDrop
        anchors.fill: parent
        onEntered: drag => {
            drag.accept(Qt.MoveAction);
            win.dropTargetPath = pane.folderPath;
        }
        onExited: if (win.dropTargetPath === pane.folderPath)
            win.dropTargetPath = "";
        onDropped: drop => {
            const sources = backend.dropSources(drop.urls);
            if (sources.length > 0)
                backend.movePaths(sources, pane.folderPath);
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Pane header: Up, folder name, quick Home/Downloads pills, Close.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 38

            Rectangle {
                anchors.fill: parent
                color: Style.sunken
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 6

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Style.smallRadius
                    color: upHover.hovered ? Style.hover : "transparent"
                    opacity: pane.folderPath !== "/" ? 1 : 0.35

                    Glyph {
                        anchors.centerIn: parent
                        name: "back"
                        size: 14
                        color: theme.foreground
                    }
                    HoverHandler { id: upHover }
                    MouseArea {
                        anchors.fill: parent
                        enabled: pane.folderPath !== "/"
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pane.openFolder(backend.parentFolder(pane.folderPath))
                    }
                }

                Glyph {
                    name: "folder"
                    size: 13
                    color: theme.accent
                }

                Text {
                    Layout.fillWidth: true
                    text: backend.fileName(pane.folderPath) || "/"
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideMiddle
                }

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Style.smallRadius
                    color: homeJumpHover.hovered ? Style.hover : "transparent"

                    Glyph {
                        anchors.centerIn: parent
                        name: "home"
                        size: 13
                        color: Style.secondary
                    }
                    ToolTip.visible: homeJumpHover.hovered
                    ToolTip.text: qsTr("Home")
                    ToolTip.delay: 450
                    HoverHandler { id: homeJumpHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pane.openFolder(backend.homePath)
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Style.smallRadius
                    color: dlJumpHover.hovered ? Style.hover : "transparent"

                    Glyph {
                        anchors.centerIn: parent
                        name: "download"
                        size: 13
                        color: Style.secondary
                    }
                    ToolTip.visible: dlJumpHover.hovered
                    ToolTip.text: qsTr("Downloads")
                    ToolTip.delay: 450
                    HoverHandler { id: dlJumpHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pane.openFolder(backend.downloadsPath)
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 24
                    Layout.preferredHeight: 24
                    radius: Style.smallRadius
                    color: closeSplitHover.hovered ? Style.hover : "transparent"

                    Glyph {
                        anchors.centerIn: parent
                        name: "close"
                        size: 13
                        color: Style.secondary
                    }
                    HoverHandler { id: closeSplitHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pane.closeAsked()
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

        // File list in this split folder.
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: splitList
                anchors.fill: parent
                topMargin: 5
                bottomMargin: 8
                clip: true
                spacing: 2
                model: pane.rows
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Item {
                    id: row
                    required property var modelData
                    width: splitList.width
                    height: 32

                    readonly property bool selected: pane.selectedPath === row.modelData.path
                    readonly property string dropPath: row.modelData.isDir ? row.modelData.path : ""
                    readonly property bool isDropTarget: row.modelData.isDir && (win.dropTargetPath === row.modelData.path || subDrop.containsDrag)

                    Item { id: splitDragProxy; width: 1; height: 1; visible: false }

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        radius: Style.smallRadius
                        color: row.isDropTarget ? Style.dropFill
                             : row.selected ? Style.selection
                             : rowPointer.containsMouse ? Style.hover : "transparent"
                        border.width: row.isDropTarget ? 1.5 : 0
                        border.color: theme.accent
                        Behavior on color { ColorAnimation { duration: 90 } }

                        Item {
                            id: iconWrap
                            anchors.left: parent.left
                            anchors.leftMargin: 7
                            anchors.verticalCenter: parent.verticalCenter
                            width: 20
                            height: 20

                            Rectangle {
                                anchors.fill: parent
                                radius: 4
                                color: Style.panel
                                visible: splitThumb.visible
                                clip: true

                                Image {
                                    id: splitThumb
                                    anchors.fill: parent
                                    source: !row.modelData.isDir && row.modelData.thumb ? row.modelData.thumb : ""
                                    sourceSize.width: 44
                                    sourceSize.height: 44
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    smooth: true
                                    visible: status === Image.Ready
                                }
                            }

                            Glyph {
                                anchors.centerIn: parent
                                visible: !splitThumb.visible
                                name: pane.iconFor(row.modelData)
                                size: 14
                                color: row.isDropTarget || row.modelData.isDir ? theme.accent : Style.secondary
                            }
                        }

                        Text {
                            anchors.left: iconWrap.right
                            anchors.leftMargin: 8
                            anchors.right: splitTrailing.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.name
                            font.pixelSize: 12
                            font.weight: row.selected ? Font.DemiBold : Font.Normal
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }

                        Item {
                            id: splitTrailing
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: row.modelData.isDir ? 12 : splitSize.implicitWidth
                            height: parent.height

                            Text {
                                visible: row.modelData.isDir
                                anchors.centerIn: parent
                                text: "›"
                                font.pixelSize: 13
                                color: Style.muted
                            }
                            Text {
                                id: splitSize
                                visible: !row.modelData.isDir
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                text: row.modelData.sizeText || ""
                                font.pixelSize: 10
                                color: Style.muted
                            }
                        }
                    }

                    DropArea {
                        id: subDrop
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

                    MouseArea {
                        id: rowPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        drag.target: splitDragProxy
                        drag.threshold: 8
                        preventStealing: true
                        cursorShape: Qt.PointingHandCursor
                        onPressed: mouse => {
                            if (mouse.modifiers & Qt.AltModifier) {
                                backend.startExternalDrag(win, [row.modelData.path]);
                                return;
                            }
                            win.beginDrag(row.modelData.name,
                                          row.modelData.isDir ? qsTr("Folder") : row.modelData.kind + (row.modelData.sizeText ? " · " + row.modelData.sizeText : ""),
                                          pane.iconFor(row.modelData),
                                          row, [row.modelData.path]);
                        }
                        onPositionChanged: mouse => {
                            if (!rowPointer.drag.active)
                                return;
                            const at = mapToItem(null, mouse.x, mouse.y);
                            win.updateDrag(at.x, at.y);
                        }
                        onReleased: mouse => win.finishDrag(mouse.modifiers)
                        onCanceled: {
                            win.endDrag();
                            backend.setDragPaths([]);
                        }
                        onClicked: {
                            pane.selectedPath = row.modelData.path;
                            if (row.modelData.isDir)
                                pane.openFolder(row.modelData.path);
                        }
                        onDoubleClicked: {
                            if (row.modelData.isDir)
                                pane.openFolder(row.modelData.path);
                            else
                                backend.openPath(row.modelData.path);
                        }
                    }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: pane.rows.length === 0
                text: qsTr("Empty")
                font.pixelSize: 11
                color: Style.muted
            }
        }
    }
}
