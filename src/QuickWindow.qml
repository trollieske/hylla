import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// The small window that drops in over whatever you are doing: type what you
// remember, step through what matches, and open it without leaving the app you
// were in. `shelf --quick`, on a keybinding of its own.
ApplicationWindow {
    id: quick
    width: 680
    height: 460
    visible: true
    title: qsTr("Quick Search")
    color: theme.background
    flags: Qt.Dialog

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property string query: backend.query

    function openIt() {
        backend.open(backend.selectedIndex);
        Qt.quit();
    }

    function revealIt() {
        backend.reveal(backend.selectedIndex);
        Qt.quit();
    }

    Component.onCompleted: {
        // Everything, newest first, until a word narrows it.
        backend.setSection("recents");
        field.forceActiveFocus();
    }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: quick.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // The field, with the icon that says what this window is.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                color: "transparent"

                Glyph {
                    id: searchGlyph
                    name: "search"
                    size: 18
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: Style.secondary
                }

                TextField {
                    id: field
                    objectName: "quickField"
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.foreground
                    font.pixelSize: 16
                    background: Item {}
                    padding: 0
                    selectByMouse: true
                    onTextEdited: backend.setQuery(text)
                    onAccepted: quick.openIt()
                    Keys.onEscapePressed: Qt.quit()
                    Keys.onDownPressed: backend.selectNext(1)
                    Keys.onUpPressed: backend.selectNext(-1)

                    Connections {
                        target: backend
                        function onQueryChanged() {
                            if (field.text !== backend.query)
                                field.text = backend.query;
                        }
                    }
                }

                Text {
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Search: pdfs from last week")
                    font.pixelSize: 16
                    color: Style.muted
                    visible: field.text === ""
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Style.hairline
            }

            // The matches, as few lines each.
            ListView {
                id: results
                objectName: "quickResults"
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: backend.files
                currentIndex: backend.selectedIndex
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                onCurrentIndexChanged: if (currentIndex >= 0 && currentIndex !== backend.selectedIndex) backend.select(currentIndex)

                delegate: Item {
                    id: row
                    required property int entryRow
                    required property string name
                    required property string path
                    required property string thumb
                    required property string kind
                    required property string sizeText
                    required property string folderName
                    required property string preview

                    readonly property bool selected: row.entryRow === backend.selectedIndex

                    width: results.width
                    height: 52

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        anchors.topMargin: 2
                        anchors.bottomMargin: 2
                        radius: Style.controlRadius
                        color: row.selected ? theme.accent
                             : rowHover.hovered ? Style.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: 90 } }

                        Rectangle {
                            id: tile
                            width: 34
                            height: 34
                            radius: Style.smallRadius
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            color: row.selected
                                   ? Qt.rgba(theme.accentForeground.r, theme.accentForeground.g, theme.accentForeground.b, 0.16)
                                   : Style.panel
                            clip: true

                            Image {
                                id: picture
                                anchors.fill: parent
                                source: row.thumb
                                sourceSize.width: 96
                                sourceSize.height: 96
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                visible: status === Image.Ready
                            }

                            Glyph {
                                anchors.centerIn: parent
                                visible: !picture.visible
                                name: row.preview === "audio" ? "music" : row.preview === "video" ? "videos" : row.preview === "image" ? "images" : "documents"
                                size: 16
                                color: row.selected ? theme.accentForeground : Style.secondary
                            }
                        }

                        Column {
                            anchors.left: tile.right
                            anchors.leftMargin: 12
                            anchors.right: detail.left
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                width: parent.width
                                text: row.name
                                font.pixelSize: 13
                                font.weight: row.selected ? Font.DemiBold : Font.Normal
                                color: row.selected ? theme.accentForeground : theme.foreground
                                elide: Text.ElideMiddle
                            }
                            Text {
                                width: parent.width
                                text: row.folderName
                                font.pixelSize: 10
                                color: row.selected ? theme.accentForeground : Style.muted
                                opacity: row.selected ? 0.8 : 1
                                elide: Text.ElideMiddle
                            }
                        }

                        Text {
                            id: detail
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.sizeText === "" ? row.kind : row.kind + " · " + row.sizeText
                            font.pixelSize: 10
                            color: row.selected ? theme.accentForeground : Style.muted
                            opacity: row.selected ? 0.85 : 1
                        }
                    }

                    HoverHandler { id: rowHover }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            results.currentIndex = row.entryRow;
                            backend.select(row.entryRow);
                        }
                        onDoubleClicked: {
                            backend.select(row.entryRow);
                            quick.openIt();
                        }
                    }
                }
            }

            // What the keys do, and what the search understood.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                color: "transparent"

                Rectangle {
                    anchors.top: parent.top
                    width: parent.width
                    height: 1
                    color: Style.hairline
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    spacing: 14

                    Repeater {
                        model: backend.chips

                        delegate: Rectangle {
                            required property var modelData
                            Layout.preferredHeight: 22
                            Layout.preferredWidth: chipText.implicitWidth + 16
                            radius: 11
                            color: Style.accentSoft

                            Text {
                                id: chipText
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 10
                                color: theme.foreground
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: qsTr("%n files", "", backend.fileCount) + " · " + qsTr("↵ open · esc close")
                        font.pixelSize: 10
                        color: Style.muted
                    }
                }
            }
        }
    }

    // The two keys this window adds: Enter opens, Shift+Enter shows where the
    // file lives.
    Shortcut { sequence: "Shift+Return"; onActivated: quick.revealIt() }
    Shortcut { sequence: "Ctrl+Return"; onActivated: quick.revealIt() }
}
