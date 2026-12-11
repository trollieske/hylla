import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// Every file as a rectangle whose area is its share of the whole, laid out to
// be as square as a mosaic allows and colored by what kind of file it is. The
// big ones are impossible to miss, which is the point: this is where you find
// the file that is eating the disk.
Item {
    id: view

    property var tiles: []
    property var hovered: null
    // The same set of paths the file views pick, so the context menu and the
    // actions on it mean the same thing here as everywhere else.
    property var picked: ({})

    signal activate(int row)
    signal pick(int row, int modifiers)
    signal context(int row)

    readonly property color muted: Style.secondary

    // The mosaic is only recomputed when the size settles, not on every frame
    // of a resize.
    function rebuild() {
        if (mosaic.width < 40 || mosaic.height < 40)
            return;
        tiles = backend.treemap(mosaic.width, mosaic.height);
    }

    Timer {
        id: settle
        interval: 70
        onTriggered: view.rebuild()
    }

    Connections {
        target: backend
        function onIndexChanged() { settle.restart(); }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 20

        // The mosaic.
        Item {
            id: mosaic
            Layout.fillWidth: true
            Layout.fillHeight: true

            Repeater {
                model: view.tiles

                delegate: Rectangle {
                    id: tile
                    required property var modelData

                    x: modelData.x
                    y: modelData.y
                    width: Math.max(0, modelData.w - 1)
                    height: Math.max(0, modelData.h - 1)
                    radius: Math.min(3, Style.radius)
                    color: Style.categoryColor(modelData.category)
                    opacity: tilePointer.containsMouse || tile.picked ? 1.0 : 0.82
                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    border.width: 0

                    // Only the tiles with room for it say what they hold.
                    Column {
                        anchors.fill: parent
                        anchors.margins: 6
                        spacing: 1
                        visible: tile.width > 74 && tile.height > 44

                        Text {
                            width: parent.width
                            text: tile.modelData.name
                            font.pixelSize: tile.width > 150 ? 12 : 10
                            font.weight: Font.Medium
                            color: Style.onColor(Style.categoryColor(tile.modelData.category))
                            elide: Text.ElideMiddle
                        }
                        Text {
                            width: parent.width
                            text: tile.modelData.sizeText
                            font.pixelSize: tile.width > 150 ? 10 : 9
                            color: Style.onColor(Style.categoryColor(tile.modelData.category))
                            opacity: 0.8
                            elide: Text.ElideRight
                        }
                    }

                    // A picked file is outlined and marked, so a multi-file
                    // choice is visible in the mosaic itself.
                    readonly property bool picked: !tile.modelData.rest && view.picked[tile.modelData.path] === true

                    Rectangle {
                        visible: tile.picked
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: tile.radius
                        color: "transparent"
                        border.width: 2
                        border.color: theme.foreground
                        opacity: 0.85
                    }

                    HoverHandler {
                        id: tileHover
                        onHoveredChanged: {
                            if (hovered)
                                view.hovered = tile.modelData;
                            else if (view.hovered === tile.modelData)
                                view.hovered = null;
                        }
                    }

                    MouseArea {
                        id: tilePointer
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (tile.modelData.rest) {
                                backend.setSection("large");
                                return;
                            }
                            const row = backend.rowForPath(tile.modelData.path);
                            if (row < 0)
                                return;
                            view.pick(row, mouse.button === Qt.RightButton ? Qt.NoModifier : mouse.modifiers);
                            if (mouse.button === Qt.RightButton)
                                view.context(row);
                        }
                        onDoubleClicked: {
                            if (tile.modelData.rest)
                                return;
                            const row = backend.rowForPath(tile.modelData.path);
                            if (row >= 0)
                                view.activate(row);
                        }
                    }
                }
            }

            // What the pointer is over, said in full, because a mosaic tile is
            // never wide enough for a long file name.
            Rectangle {
                id: tip
                visible: hovered !== null
                width: tipRow.implicitWidth + 22
                height: 30
                radius: Math.min(6, Style.radius)
                color: theme.colors.darker_background || Qt.darker(theme.background, 1.4)
                border.width: 1
                border.color: Style.hairline
                x: Math.max(0, Math.min(mosaic.width - width, (hovered ? hovered.x : 0) + (hovered ? hovered.width : 0) / 2 - width / 2))
                y: 8

                Row {
                    id: tipRow
                    anchors.centerIn: parent
                    spacing: 8
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: hovered ? hovered.name : ""
                        font.pixelSize: 11
                        color: theme.foreground
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: hovered ? hovered.sizeText : ""
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Style.categoryColor(hovered ? hovered.category : "")
                    }
                }
            }

            onWidthChanged: settle.restart()
            onHeightChanged: settle.restart()

            // What a pick can be turned into, without leaving the mosaic.
            Rectangle {
                id: pickBar
                visible: pickedCount > 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 14
                height: 38
                width: pickRow.implicitWidth + 24
                radius: Style.chipRadius
                color: theme.background
                border.width: 1
                border.color: Style.accentHairline

                readonly property int pickedCount: Object.keys(view.picked).length

                Row {
                    id: pickRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("%n files", "", pickBar.pickedCount) + " · " + backend.sizeForPaths(Object.keys(view.picked))
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: theme.accent
                    }
                    Rectangle { width: 1; height: 14; color: Style.hairline; anchors.verticalCenter: parent.verticalCenter }
                    Rectangle {
                        height: 24; width: scTxt.implicitWidth + 14; radius: Style.chipRadius
                        color: scHover.containsMouse ? Style.controlHover : Style.control
                        anchors.verticalCenter: parent.verticalCenter
                        Text { id: scTxt; anchors.centerIn: parent; text: qsTr("Compress"); font.pixelSize: 11; color: theme.foreground }
                        MouseArea { id: scHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.compressPaths(Object.keys(view.picked)) }
                    }
                    Rectangle {
                        height: 24; width: stTxt.implicitWidth + 14; radius: Style.chipRadius
                        color: stHover.containsMouse ? Style.dangerSoft : Style.control
                        anchors.verticalCenter: parent.verticalCenter
                        Text { id: stTxt; anchors.centerIn: parent; text: qsTr("Trash"); font.pixelSize: 11; color: stHover.containsMouse ? Style.danger : theme.foreground }
                        MouseArea { id: stHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.trashPaths(Object.keys(view.picked)) }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Clear")
                        font.pixelSize: 11
                        color: Style.secondary
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.picked = ({})
                        }
                    }
                }
            }

            // An empty library says so instead of showing a blank rectangle.
            Text {
                anchors.centerIn: parent
                visible: view.tiles.length === 0
                text: qsTr("Nothing to measure yet")
                font.pixelSize: 13
                color: view.muted
            }
        }

        // The biggest files, weighed against the whole library.
        ColumnLayout {
            Layout.preferredWidth: 300
            Layout.minimumWidth: 240
            Layout.maximumWidth: 340
            Layout.fillHeight: true
            spacing: 10

            Text {
                text: qsTr("Biggest files")
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: theme.foreground
            }
            Text {
                Layout.fillWidth: true
                text: qsTr("%1 in your library").arg(backend.sizeText(backend.libraryBytes))
                font.pixelSize: 11
                color: view.muted
            }

            // The disk itself, not only the library, so the numbers have a
            // frame: how much of the machine these files are using.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 6

                    Rectangle {
                        anchors.fill: parent
                        radius: 3
                        color: Style.hairline
                    }
                    Rectangle {
                        width: backend.diskTotal > 0 ? parent.width * (1 - backend.diskFree / backend.diskTotal) : 0
                        height: parent.height
                        radius: 3
                        color: theme.accent
                        opacity: 0.85
                        Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: qsTr("%1 free of %2").arg(backend.sizeText(backend.diskFree)).arg(backend.sizeText(backend.diskTotal))
                    font.pixelSize: 10
                    color: view.muted
                    elide: Text.ElideRight
                }
            }

            ListView {
                id: biggest
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                model: backend.largestFiles
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Item {
                    id: biggestRow
                    required property var modelData
                    width: ListView.view ? ListView.view.width : 0
                    height: 44

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.min(4, Style.radius)
                        color: biggestHover.hovered ? Style.hover : "transparent"
                    }

                    // A bar behind the name, so the sizes can be compared by
                    // eye and not by reading four numbers.
                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        height: 30
                        width: Math.max(2, parent.width * Math.min(1, biggestRow.modelData.share * 6))
                        radius: Math.min(4, Style.radius)
                        color: Style.categoryColor(biggestRow.modelData.category)
                        opacity: 0.22
                    }

                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.right: sizeLabel.left
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1

                        Text {
                            width: parent.width
                            text: biggestRow.modelData.name
                            font.pixelSize: 11
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }
                        Text {
                            width: parent.width
                            text: biggestRow.modelData.folder.split("/").filter(function (part) { return part !== ""; }).pop()
                            font.pixelSize: 9
                            color: view.muted
                            elide: Text.ElideMiddle
                        }
                    }

                    Text {
                        id: sizeLabel
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        text: biggestRow.modelData.sizeText
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: view.muted
                    }

                    HoverHandler { id: biggestHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.openPath(biggestRow.modelData.path)
                    }
                }
            }
        }
    }

    Component.onCompleted: settle.restart()
    onVisibleChanged: if (visible) settle.restart()
}
