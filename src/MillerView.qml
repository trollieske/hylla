import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// The Finder's columns: the folders above, the one you are in, and what is
// picked inside it. A click on a folder steps into it and the columns move.
Item {
    id: view

    // Each column carries its own rows, read when the folder changes: a
    // function called from a binding would be read once and never again.
    property var columns: []
    property var preview: ({ path: "", name: "", rows: [] })

    function rebuild() {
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
    }

    function updatePreview() {
        const picked = backend.current.path || "";
        if (backend.current.isDir === true && picked !== "") {
            preview = { path: picked, name: backend.current.name, rows: backend.listing(picked) };
        } else {
            preview = { path: "", name: "", rows: [] };
        }
    }

    Connections {
        target: backend
        function onViewChanged() { view.rebuild(); }
        function onSelectedChanged() { view.updatePreview(); }
    }

    Component.onCompleted: rebuild()

    RowLayout {
        anchors.fill: parent
        spacing: 1

        Repeater {
            model: view.columns

            delegate: Item {
                id: column
                required property var modelData
                required property int index

                // The folder this column's selection leads to: the next
                // column's folder, so the way through is marked in both.
                readonly property string leadsTo: column.index + 1 < view.columns.length
                                                   ? view.columns[column.index + 1].path
                                                   : (view.preview.path !== "" ? view.preview.path : backend.current.path)

                // Every column of the tree is the same width, so the columns
                // line up like the Finder's. The preview beside them takes
                // whatever is left.
                Layout.preferredWidth: 270
                Layout.maximumWidth: 270
                Layout.fillHeight: true

                Rectangle {
                    anchors.fill: parent
                    anchors.rightMargin: 1
                    color: "transparent"
                }

                ListView {
                    id: columnList
                    anchors.fill: parent
                    clip: true
                    model: column.modelData.rows
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                    cacheBuffer: 2000

                    delegate: Rectangle {
                        id: row
                        required property var modelData

                        width: columnList.width
                        height: 30
                        readonly property bool picked: row.modelData.path === column.leadsTo
                        color: row.picked ? theme.colors.selection
                             : win.dropTargetPath === row.modelData.path ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.22)
                             : rowPointer.containsMouse ? Style.hover : "transparent"
                        border.width: win.dropTargetPath === row.modelData.path ?  1 : 0
                        border.color: theme.accent

                        readonly property string dropPath: row.modelData.isDir ? row.modelData.path : ""

                        Glyph {
                            id: rowIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            name: row.modelData.isDir ? "folder"
                                : row.modelData.preview === "image" ? "images"
                                : row.modelData.preview === "video" ? "videos"
                                : row.modelData.preview === "audio" ? "music" : "documents"
                            size: 14
                            color: row.modelData.isDir ? theme.accent : Style.secondary
                        }

                        Text {
                            anchors.left: rowIcon.right
                            anchors.leftMargin: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 28
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.name
                            font.pixelSize: 12
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.isDir ? "" : row.modelData.sizeText
                            font.pixelSize: 10
                            color: Style.muted
                        }

                        MouseArea {
                            id: rowPointer
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                const index = backend.rowForPath(row.modelData.path);
                                if (index >= 0)
                                    backend.select(index);
                                if (mouse.button === Qt.RightButton) {
                                    if (index >= 0)
                                        win.openContextMenu(index);
                                    return;
                                }
                                // A click on a folder steps into it, as the
                                // Finder does: the columns are the way through.
                                if (row.modelData.isDir)
                                    backend.navigate(row.modelData.path);
                            }
                        }

                        DropArea {
                            anchors.fill: parent
                            enabled: row.modelData.isDir
                            onEntered: drag => drag.accept(Qt.MoveAction)
                            onDropped: drop => {
                                if (drop.hasUrls)
                                    backend.movePaths(backend.localPaths(drop.urls), row.modelData.path);
                            }
                        }
                    }
                }
            }
        }

        // What is in the folder picked in the last column.
        Item {
            id: previewColumn
            visible: view.preview.path !== ""
            Layout.preferredWidth: 270
            Layout.fillWidth: true
            Layout.maximumWidth: 360
            Layout.fillHeight: true

            ListView {
                anchors.fill: parent
                clip: true
                model: view.preview.rows
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                cacheBuffer: 2000

                delegate: Rectangle {
                    id: previewRow
                    required property var modelData
                    width: previewColumn.width
                    height: 30
                    readonly property bool picked: previewRow.modelData.path === backend.current.path
                    color: previewRow.picked ? theme.colors.selection
                         : previewPointer.containsMouse ? Style.hover : "transparent"

                    Glyph {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: previewRow.modelData.isDir ? "folder"
                            : previewRow.modelData.preview === "image" ? "images"
                            : previewRow.modelData.preview === "video" ? "videos" : "documents"
                        size: 13
                        color: previewRow.modelData.isDir ? theme.accent : Style.secondary
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 32
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: previewRow.modelData.name
                        font.pixelSize: 11
                        color: theme.foreground
                        elide: Text.ElideMiddle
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
    }
}
