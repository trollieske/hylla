import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// The Finder's columns: the folders above, this one, and whatever is picked
// inside it. A single click on a folder steps into it and the columns slide.
Item {
    id: view

    readonly property var chain: backend.folderChain()
    readonly property string here: backend.folder

    // The folder picked in the last column, if any: its own contents become
    // the third column, the way Finder previews the next step.
    property string next: ""

    function syncNext() {
        next = backend.current.isDir === true ? String(backend.current.path) : "";
    }
    Connections {
        target: backend
        function onSelectedChanged() { view.syncNext(); }
        function onViewChanged() { view.next = ""; }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 1

        // One column per folder in the chain, then the one picked inside it.
        Repeater {
            model: view.chain

            delegate: Item {
                id: column
                required property var modelData
                required property int index

                Layout.fillWidth: column.index === view.chain.length - 1 && view.next === "" ? 1 : 0
                Layout.preferredWidth: column.index === view.chain.length - 1 && view.next === "" ? -1 : 260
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
                    model: backend.listing(column.modelData.path)
                    currentIndex: column.index === view.chain.length - 1 ? backend.selectedIndex : -1
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    onCurrentIndexChanged: if (column.index === view.chain.length - 1 && currentIndex >= 0 && currentIndex !== backend.selectedIndex)
                        backend.select(currentIndex)

                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index

                        width: columnList.width
                        height: 30
                        color: (column.index === view.chain.length - 1 && row.index === backend.selectedIndex)
                               ? theme.colors.selection
                               : rowPointer.containsMouse ? Style.hover : "transparent"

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
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.modelData.name
                            font.pixelSize: 12
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }

                        MouseArea {
                            id: rowPointer
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (column.index === view.chain.length - 1 && row.modelData.isDir) {
                                    backend.navigate(row.modelData.path);
                                    return;
                                }
                                const rowIndex = backend.rowForPath(row.modelData.path);
                                if (rowIndex >= 0) {
                                    backend.select(rowIndex);
                                    if (mouse.button === Qt.RightButton)
                                        win.openContextMenu(rowIndex);
                                }
                            }
                        }
                    }
                }
            }
        }

        // The picked folder's own contents, as the third column.
        Item {
            id: nextColumn
            visible: view.next !== ""
            Layout.preferredWidth: 260
            Layout.fillHeight: true

            ListView {
                anchors.fill: parent
                clip: true
                model: backend.listing(view.next)
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Rectangle {
                    id: nextRow
                    required property var modelData
                    width: nextColumn.width
                    height: 30
                    color: nextPointer.containsMouse ? Style.hover : "transparent"

                    Glyph {
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        name: nextRow.modelData.isDir ? "folder" : "documents"
                        size: 13
                        color: nextRow.modelData.isDir ? theme.accent : Style.secondary
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 32
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: nextRow.modelData.name
                        font.pixelSize: 11
                        color: Style.secondary
                        elide: Text.ElideMiddle
                    }
                    MouseArea {
                        id: nextPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.navigate(nextRow.modelData.isDir ? nextRow.modelData.path
                                                                             : backend.parentFolder(nextRow.modelData.path))
                    }
                }
            }
        }
    }
}
