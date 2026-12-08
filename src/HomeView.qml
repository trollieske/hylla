import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// The room the files live in: what there is, what it weighs, what came in
// last, and the two places that give space back. Everything here is a door
// into a section, never a place of its own to edit.
Flickable {
    id: home
    clip: true
    contentHeight: column.implicitHeight + 48
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    readonly property color muted: Style.secondary

    Column {
        id: column
        x: 24
        y: 4
        width: home.width - 48
        spacing: 26

        // Freeing space, as one card with the number that matters on it.
        Rectangle {
            width: parent.width
            height: 132
            radius: theme.radius
            border.width: 1
            border.color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.35)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.20) }
                GradientStop { position: 1; color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.04) }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 20

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: !backend.duplicatesScanned ? qsTr("See what you can get back")
                              : backend.reclaimable > 0 ? qsTr("Free up %1").arg(backend.reclaimableText)
                              : qsTr("Nothing to clear out")
                        font.pixelSize: home.width < 780 ? 21 : 26
                        font.weight: Font.DemiBold
                        color: theme.foreground
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 460
                        text: !backend.duplicatesScanned
                              ? qsTr("Copies of the same file, installers you already ran, screenshots you forgot. Look, then decide what goes.")
                              : backend.reclaimable > 0
                                ? qsTr("Everything here goes to the trash, so you can always put it back.")
                                : qsTr("Duplicates and Clean Up found nothing worth your time. Your shelves are tidy.")
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font.pixelSize: 12
                        color: home.muted
                    }
                }

                RowLayout {
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 10

                    Button {
                        text: backend.duplicatesScanned ? qsTr("Duplicates") : qsTr("Look for copies")
                        highlighted: true
                        font.pixelSize: home.width < 780 ? 11 : 13
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.setSection("duplicates")
                    }
                    Button {
                        text: qsTr("Clean Up")
                        font.pixelSize: home.width < 780 ? 11 : 13
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.setSection("cleanup")
                    }
                }
            }
        }

        Text {
            text: qsTr("Your shelves")
            font.pixelSize: 13
            font.weight: Font.DemiBold
            font.letterSpacing: 0.3
            color: theme.foreground
        }

        // One card per kind of file, three to a row, shrinking to fit a narrow
        // window rather than clipping.
        Grid {
            id: shelves
            width: parent.width
            columns: width < 720 ? 2 : 3
            spacing: 12

            readonly property int cardWidth: Math.floor((width - (columns - 1) * spacing) / columns)

            Repeater {
                model: backend.shelves

                delegate: Rectangle {
                    id: shelf
                    required property var modelData
                    width: shelves.cardWidth
                    height: 92
                    radius: theme.radius
                    color: hover.hovered ? Style.hover : Style.panel
                    Behavior on color { ColorAnimation { duration: 90 } }

                    Rectangle {
                        id: badge
                        width: 42
                        height: 42
                        radius: Math.min(8, theme.radius)
                        anchors.left: parent.left
                        anchors.leftMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)

                        Glyph {
                            anchors.centerIn: parent
                            name: shelf.modelData.key
                            size: 20
                            color: theme.accent
                        }
                    }

                    Column {
                        anchors.left: badge.right
                        anchors.leftMargin: 14
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            text: shelf.modelData.label
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: theme.foreground
                        }
                        Text {
                            text: shelf.modelData.sizeText === "" ? shelf.modelData.countText
                                                                  : shelf.modelData.countText + " · " + shelf.modelData.sizeText
                            font.pixelSize: 11
                            color: home.muted
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    HoverHandler { id: hover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setSection(shelf.modelData.key)
                    }
                }
            }
        }

        // What came in last, one row of pictures to walk along.
        Column {
            width: parent.width
            spacing: 10
            visible: backend.recentFiles.length > 0

            Text {
                text: qsTr("Recently added")
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: theme.foreground
            }

            ListView {
                width: parent.width
                height: 154
                orientation: ListView.Horizontal
                spacing: 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: backend.recentFiles

                delegate: Item {
                    id: recent
                    required property var modelData
                    width: 132
                    height: 154

                    Rectangle {
                        width: parent.width
                        height: 116
                        radius: theme.radius
                        color: Style.panel

                        Image {
                            anchors.fill: parent
                            source: recent.modelData.thumb
                            sourceSize.width: 264
                            sourceSize.height: 264
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                    Text {
                        anchors.top: parent.top
                        anchors.topMargin: 122
                        width: parent.width
                        text: recent.modelData.name
                        font.pixelSize: 11
                        color: theme.foreground
                        elide: Text.ElideMiddle
                    }
                    Text {
                        anchors.top: parent.top
                        anchors.topMargin: 138
                        width: parent.width
                        text: recent.modelData.kind + " · " + recent.modelData.sizeText
                        font.pixelSize: 10
                        color: home.muted
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.openPath(recent.modelData.path)
                    }
                }
            }
        }

        // The clean up cards, each one a review, never a delete.
        Column {
            width: parent.width
            spacing: 10
            visible: backend.cleanup.length > 0

            Text {
                text: qsTr("Worth a look")
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: theme.foreground
            }

            Grid {
                id: cleanupGrid
                width: parent.width
                columns: width < 720 ? 1 : 2
                spacing: 12

                readonly property int cardWidth: Math.floor((width - (columns - 1) * spacing) / columns)

                Repeater {
                    model: backend.cleanup

                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        width: cleanupGrid.cardWidth
                        height: 68
                        radius: theme.radius
                        color: cardHover.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.07)
                                                 : (Style.panel)

                        Glyph {
                            id: cardGlyph
                            name: card.modelData.icon
                            size: 18
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            color: theme.colors.red || theme.accent
                        }

                        Column {
                            anchors.left: cardGlyph.right
                            anchors.leftMargin: 12
                            anchors.right: amount.left
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                text: card.modelData.title
                                font.pixelSize: 13
                                font.weight: Font.Medium
                                color: theme.foreground
                                elide: Text.ElideRight
                                width: parent.width
                            }
                            Text {
                                text: card.modelData.countText
                                font.pixelSize: 11
                                color: home.muted
                                elide: Text.ElideRight
                                width: parent.width
                            }
                        }

                        Text {
                            id: amount
                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: card.modelData.sizeText
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: theme.foreground
                        }

                        HoverHandler { id: cardHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.openCleanup(card.modelData.id)
                        }
                    }
                }
            }
        }

        Item { width: 1; height: 8 }
    }
}
