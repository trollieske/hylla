import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "style"

// The library at a glance: what kind of file, where it came from, and the two
// places that get space back. A row is one section; the section it is on is
// tinted with the theme's selection color.
Rectangle {
    id: sidebar

    property string current: backend.section
    signal chosen(string section)

    color: Style.sunken
    implicitWidth: 236

    component NavRow: Item {
        id: row
        required property string sectionKey
        required property string label
        required property string icon
        property string trailing: ""

        width: sidebar.width - 24
        height: 34

        readonly property bool active: sidebar.current === sectionKey

        Rectangle {
            anchors.fill: parent
            radius: Math.min(6, theme.radius)
            color: row.active ? theme.colors.selection : hover.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.06) : "transparent"
            Behavior on color { ColorAnimation { duration: 90 } }
        }

        // The section you are in, marked the way the desktop marks a thing.
        Rectangle {
            width: 3
            height: parent.height - 12
            radius: 1.5
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            color: theme.accent
            opacity: row.active ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        Glyph {
            id: glyph
            name: row.icon
            size: 16
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            color: row.active ? theme.foreground : (Style.secondary)
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: glyph.right
            anchors.leftMargin: 10
            anchors.right: trailingText.left
            anchors.rightMargin: 8
            text: row.label
            elide: Text.ElideRight
            font.pixelSize: 13
            font.weight: row.active ? Font.DemiBold : Font.Normal
            color: row.active ? theme.foreground : (Style.secondary)
        }

        Text {
            id: trailingText
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            anchors.rightMargin: 10
            text: row.trailing
            font.pixelSize: 11
            color: Style.secondary
            visible: text !== ""
        }

        HoverHandler { id: hover }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sidebar.chosen(row.sectionKey)
        }
    }

    component NavHeading: Text {
        width: sidebar.width - 28
        leftPadding: 12
        topPadding: 14
        bottomPadding: 4
        font.pixelSize: 10
        font.letterSpacing: 1.1
        font.weight: Font.DemiBold
        color: Style.secondary
        opacity: 0.85
        text: qsTr("LIBRARY").toUpperCase()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // The name, small enough to stay out of the way.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 58

            RowLayout {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 10
                    Layout.preferredHeight: 10
                    radius: 5
                    color: theme.accent
                }
                Text {
                    text: qsTr("Shelf")
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.4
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

                Item { width: 1; height: 6 }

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

                NavHeading { text: qsTr("LIBRARY") }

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

                NavHeading { text: qsTr("SMART") }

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
                }

                NavHeading { text: qsTr("CLEAN UP") }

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
                    text: qsTr("PINNED")
                    visible: backend.pins.length > 0
                }

                Repeater {
                    model: backend.pins

                    delegate: Item {
                        id: pinRow
                        required property var modelData
                        width: sidebar.width
                        height: 30

                        readonly property bool active: backend.section === "folder" && backend.folder === modelData.path

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 12
                            radius: Math.min(6, theme.radius)
                            color: pinRow.active ? theme.colors.selection : pinHover.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.06) : "transparent"
                        }

                        Glyph {
                            id: pinGlyph
                            name: "folder"
                            size: 14
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 22
                            color: Style.secondary
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: pinGlyph.right
                            anchors.leftMargin: 9
                            anchors.right: parent.right
                            anchors.rightMargin: 26
                            text: modelData.name
                            elide: Text.ElideMiddle
                            font.pixelSize: 12
                            color: Style.secondary
                        }

                        HoverHandler { id: pinHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    pinMenu.path = pinRow.modelData.path
                                    pinMenu.popup()
                                } else {
                                    backend.navigate(pinRow.modelData.path)
                                }
                            }
                        }

                        Menu {
                            id: pinMenu
                            property string path: ""
                            MenuItem {
                                text: qsTr("Unpin")
                                onTriggered: backend.unpin(pinMenu.path)
                            }
                        }
                    }
                }

                Item { width: 1; height: 16 }
            }
        }
    }

    Rectangle {
        width: 1
        height: parent.height
        anchors.right: parent.right
        color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.06)
    }
}
