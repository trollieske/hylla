import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// The library at a glance: what kind of file, where it came from, and the two
// places that get space back. A row is one section; the one you are in is
// tinted with the theme's selection color and marked with the accent.
Rectangle {
    id: sidebar

    property string current: backend.section
    signal chosen(string section)

    color: Style.sunken
    implicitWidth: 240

    readonly property int rowHeight: 31

    component NavRow: Item {
        id: row
        required property string sectionKey
        required property string label
        required property string icon
        property string trailing: ""
        property bool shown: true

        width: sidebar.width
        height: sidebar.rowHeight
        visible: shown

        readonly property bool active: sidebar.current === sectionKey

        Item {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8

            Rectangle {
                anchors.fill: parent
                radius: Math.min(7, theme.radius)
                color: row.active ? theme.colors.selection
                     : hover.hovered ? Style.hover : "transparent"
                Behavior on color { ColorAnimation { duration: 110 } }
            }

            Rectangle {
                width: 2.5
                height: parent.height - 12
                radius: 1.25
                anchors.left: parent.left
                anchors.leftMargin: 2
                anchors.verticalCenter: parent.verticalCenter
                color: theme.accent
                opacity: row.active ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 130 } }
            }

            Glyph {
                id: glyph
                name: row.icon
                size: 15
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 11
                color: row.active ? theme.foreground : Style.secondary
                opacity: row.active ? 1 : 0.85
                Behavior on opacity { NumberAnimation { duration: 110 } }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: glyph.right
                anchors.leftMargin: 10
                anchors.right: count.left
                anchors.rightMargin: 8
                text: row.label
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: row.active ? Font.DemiBold : Font.Medium
                font.letterSpacing: 0.1
                color: row.active ? theme.foreground : Style.secondary
                Behavior on color { ColorAnimation { duration: 110 } }
            }

            Text {
                id: count
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 10
                text: row.trailing
                font.pixelSize: 11
                font.weight: Font.Medium
                color: row.active ? Style.secondary : Style.muted
                visible: text !== ""
            }
        }

        HoverHandler { id: hover }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sidebar.chosen(row.sectionKey)
        }
    }

    component NavHeading: Item {
        required property string label
        property bool shown: true
        width: sidebar.width
        height: shown ? 30 : 0
        visible: shown

        Text {
            x: 20
            y: 12
            text: label
            font.pixelSize: 10
            font.weight: Font.DemiBold
            font.letterSpacing: 1.15
            color: Style.muted
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // The name, small enough to stay out of the way.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 56

            RowLayout {
                anchors.left: parent.left
                anchors.leftMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Image {
                    source: "qrc:/hylla.svg"
                    sourceSize.width: 36
                    sourceSize.height: 36
                    Layout.preferredWidth: 17
                    Layout.preferredHeight: 17
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
                Text {
                    text: qsTr("Hylla")
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.7
                    color: theme.foreground
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: column
                width: sidebar.width
                spacing: 1

                NavRow {
                    sectionKey: "home"
                    label: qsTr("Home")
                    icon: "home"
                }

                NavRow {
                    sectionKey: "recents"
                    label: qsTr("Recents")
                    icon: "clock"
                }

                NavHeading { label: qsTr("LIBRARY") }

                Repeater {
                    model: backend.shelves

                    delegate: NavRow {
                        required property var modelData
                        sectionKey: modelData.key
                        label: modelData.label
                        icon: modelData.key
                        trailing: modelData.count > 0 ? String(modelData.count) : ""
                    }
                }

                NavHeading { label: qsTr("SMART") }

                NavRow {
                    sectionKey: "computer"
                    label: qsTr("Computer")
                    icon: "disk"
                }
                NavRow {
                    sectionKey: "downloads"
                    label: qsTr("Downloads")
                    icon: "download"
                }
                NavRow {
                    sectionKey: "screenshots"
                    label: qsTr("Screenshots")
                    icon: "screenshot"
                }
                NavRow {
                    sectionKey: "large"
                    label: qsTr("Large files")
                    icon: "archive"
                }
                NavRow {
                    sectionKey: "storage"
                    label: qsTr("Storage")
                    icon: "storage"
                    trailing: backend.sizeText(backend.libraryBytes)
                }
                NavRow {
                    sectionKey: "trash"
                    label: qsTr("Trash")
                    icon: "trash"
                    trailing: backend.trashCount > 0 ? String(backend.trashCount) : ""
                }

                NavHeading { label: qsTr("CLEAN UP") }

                NavRow {
                    sectionKey: "duplicates"
                    label: qsTr("Duplicates")
                    icon: "duplicates"
                    trailing: backend.duplicatesTotalText !== "0 B" ? backend.duplicatesTotalText : ""
                }
                NavRow {
                    sectionKey: "cleanup"
                    label: qsTr("Clean Up")
                    icon: "cleanup"
                    trailing: backend.reclaimableText !== "0 B" ? backend.reclaimableText : ""
                }

                NavHeading {
                    label: qsTr("SEARCHES")
                    shown: backend.searches.length > 0
                }

                Repeater {
                    model: backend.searches

                    delegate: Item {
                        id: searchRow
                        required property var modelData
                        width: sidebar.width
                        height: sidebar.rowHeight

                        readonly property bool active: backend.query === modelData.query && backend.section === "search"

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8

                            Rectangle {
                                anchors.fill: parent
                                radius: Math.min(7, theme.radius)
                                color: searchRow.active ? theme.colors.selection
                                     : searchHover.hovered ? Style.hover : "transparent"
                            }

                            Glyph {
                                id: searchGlyph
                                name: "search"
                                size: 14
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 20
                                color: searchRow.active ? theme.foreground : Style.secondary
                                opacity: searchRow.active ? 1 : 0.8
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: searchGlyph.right
                                anchors.leftMargin: 9
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                text: modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                font.weight: searchRow.active ? Font.DemiBold : Font.Normal
                                color: searchRow.active ? theme.foreground : Style.secondary
                            }
                        }

                        HoverHandler { id: searchHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    searchMenu.name = searchRow.modelData.name;
                                    searchMenu.popup();
                                } else {
                                    backend.openSearch(searchRow.modelData.query);
                                }
                            }
                        }

                        AppMenu {
                            id: searchMenu
                            property string name: ""

                            AppMenuItem {
                                text: qsTr("Forget this search")
                                onTriggered: backend.removeSearch(searchMenu.name)
                            }
                        }
                    }
                }

                // Favorites are always on show, because a place you can drop
                // things on has to be visible before you have any.
                Item {
                    width: sidebar.width
                    height: 30

                    Text {
                        x: 20
                        y: 12
                        text: qsTr("FAVORITES")
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.15
                        color: Style.muted
                    }

                    // The heading is a place to drop a folder as well.
                    DropArea {
                        anchors.fill: parent
                        onEntered: drag => drag.accept(Qt.MoveAction)
                        onDropped: drop => {
                            const sources = backend.dropSources(drop.urls);
                            if (!sources.isEmpty())
                                backend.pinDropped(sources);
                        }
                    }

                    Glyph {
                        id: addFavorite
                        name: "add"
                        size: 13
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: addFavoriteHover.containsMouse ? theme.foreground : Style.secondary

                        MouseArea {
                            id: addFavoriteHover
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.addFavorite()
                        }
                    }
                }

                // Nothing pinned yet: a place to drop a folder, and the words
                // that say so.
                Rectangle {
                    id: favoritesHint
                    visible: backend.pins.length === 0
                    width: sidebar.width - 24
                    x: 12
                    height: 38
                    radius: Math.min(7, theme.radius)
                    color: favoritesDrop.containsDrag
                           ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14) : "transparent"
                    border.width: 1
                    border.color: favoritesDrop.containsDrag ? theme.accent : Style.hairline

                    Text {
                        anchors.centerIn: parent
                        text: qsTr("Drop a folder here")
                        font.pixelSize: 10
                        color: Style.muted
                    }

                    DropArea {
                        id: favoritesDrop
                        anchors.fill: parent
                        onEntered: drag => drag.accept(Qt.MoveAction)
                        onDropped: drop => {
                            const sources = backend.dropSources(drop.urls);
                            if (!sources.isEmpty())
                                backend.pinDropped(sources);
                        }
                    }
                }

                Repeater {
                    model: backend.pins

                    delegate: Item {
                        id: pinRow
                        required property var modelData
                        width: sidebar.width
                        height: sidebar.rowHeight

                        readonly property bool active: backend.section === "folder" && backend.folder === modelData.path
                        readonly property string dropPath: modelData.path

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8

                            Rectangle {
                                anchors.fill: parent
                                radius: Math.min(7, theme.radius)
                                color: pinRow.active ? theme.colors.selection
                                     : pinDrop.containsDrag ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                                     : pinHover.hovered ? Style.hover : "transparent"
                                border.width: pinDrop.containsDrag ? 1 : 0
                                border.color: theme.accent
                            }

                            Glyph {
                                id: pinGlyph
                                name: "folder"
                                size: 14
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 20
                                color: pinRow.active ? theme.foreground : Style.secondary
                                opacity: pinRow.active ? 1 : 0.8
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: pinGlyph.right
                                anchors.leftMargin: 9
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                text: modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                font.weight: pinRow.active ? Font.DemiBold : Font.Normal
                                color: pinRow.active ? theme.foreground : Style.secondary
                            }
                        }

                        // Dropping a file on a favorite moves it there.
                        DropArea {
                            id: pinDrop
                            anchors.fill: parent
                            onEntered: drag => {
                                drag.accept(Qt.MoveAction);
                                win.dropTargetPath = pinRow.modelData.path;
                            }
                            onExited: if (win.dropTargetPath === pinRow.modelData.path)
                                win.dropTargetPath = "";
                            onDropped: drop => {
                                if (drop.hasUrls)
                                    backend.movePaths(backend.localPaths(drop.urls), pinRow.modelData.path);
                            }
                        }

                        HoverHandler { id: pinHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    pinMenu.path = pinRow.modelData.path;
                                    pinMenu.popup();
                                } else {
                                    backend.navigate(pinRow.modelData.path);
                                }
                            }
                        }

                        AppMenu {
                            id: pinMenu
                            property string path: ""

                            AppMenuItem {
                                text: qsTr("Unpin")
                                onTriggered: backend.unpin(pinMenu.path)
                            }
                            AppMenuItem {
                                text: qsTr("Open in terminal")
                                onTriggered: backend.openTerminal(pinMenu.path)
                            }
                            AppMenuItem {
                                text: qsTr("Copy path")
                                onTriggered: backend.copyPath(pinMenu.path)
                            }
                        }
                    }
                }

                Item { width: 1; height: 14 }
            }
        }

        // What the whole library comes to, always in sight.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 38

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Style.hairline
            }

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("%n files", "", backend.totalFiles - backend.appCount) + " · "
                      + backend.sizeText(backend.libraryBytes) + " · " + backend.sizeText(backend.diskFree) + " " + qsTr("free")
                font.pixelSize: 10
                color: Style.muted
                elide: Text.ElideRight
                width: parent.width - 40
            }
        }
    }

    Rectangle {
        width: 1
        height: parent.height
        anchors.right: parent.right
        color: Style.hairline
    }
}
