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
    contentHeight: column.implicitHeight + 40
    boundsBehavior: Flickable.StopAtBounds
    flickDeceleration: 1500
    maximumFlickVelocity: 2800
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    readonly property color muted: Style.secondary
    readonly property int columns: width < 780 ? 2 : 3
    // The freeable size counts up rather than jumping, so the number reads as
    // something that just happened.
    property real shownFree: backend.reclaimable
    // The "freed" pill is news, not a permanent label: it goes away on its own.
    property bool showFreed: false
    Timer { id: freedTimer; interval: 25000; onTriggered: home.showFreed = false }
    Connections {
        target: backend
        function onLastFreedChanged() {
            if (backend.lastFreedBytes > 0) {
                home.showFreed = true;
                freedTimer.restart();
            }
        }
    }
    Behavior on shownFree { NumberAnimation { duration: 650; easing.type: Easing.OutCubic } }

    Column {
        id: column
        x: 24
        y: 4
        width: home.width - 48
        spacing: 22

        // ---------------------------------------------------------- the hero
        Rectangle {
            width: parent.width
            height: 128
            radius: Style.radius
            border.width: 1
            border.color: Style.accentHairline
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.20) }
                GradientStop { position: 1; color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.03) }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 20

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 5

                    RowLayout {
                        spacing: 10

                        Glyph {
                            visible: backend.duplicatesScanned && backend.reclaimable === 0
                            name: "check_circle"
                            size: 22
                            color: theme.colors.green || theme.accent
                        }

                        Text {
                            text: !backend.duplicatesScanned ? qsTr("See what you can get back")
                                  : backend.reclaimable > 0 ? qsTr("Free up %1").arg(backend.sizeText(home.shownFree))
                                  : qsTr("Everything is tidy")
                            font.pixelSize: home.width < 820 ? 21 : 26
                            font.weight: Font.DemiBold
                            color: theme.foreground
                            elide: Text.ElideRight
                        }

                        // What the last clean up actually freed, for a while.
                        Rectangle {
                            id: freedPill
                            visible: home.showFreed && backend.lastFreedBytes > 0
                            Layout.preferredHeight: 22
                            Layout.preferredWidth: freedLabel.implicitWidth + 18
                            radius: 11
                            color: Qt.rgba(theme.colors.green ? theme.colors.green.r : theme.accent.r,
                                           theme.colors.green ? theme.colors.green.g : theme.accent.g,
                                           theme.colors.green ? theme.colors.green.b : theme.accent.b, 0.22)

                            Text {
                                id: freedLabel
                                anchors.centerIn: parent
                                text: qsTr("%1 back").arg(backend.lastFreedText)
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: theme.foreground
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 470
                        text: !backend.duplicatesScanned
                              ? qsTr("Copies of the same file, installers you already ran, screenshots you forgot. Look, then decide what goes.")
                              : backend.reclaimable > 0
                                ? qsTr("Everything here goes to the trash, so you can always put it back.")
                                : qsTr("Nothing left to clear out. Your shelves are tidy.")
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
                        text: !backend.duplicatesScanned ? qsTr("Look for copies")
                              : backend.reclaimable > 0 ? qsTr("Duplicates")
                              : qsTr("Look again")
                        highlighted: true
                        font.pixelSize: home.width < 820 ? 11 : 13
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: {
                            if (backend.duplicatesScanned && backend.reclaimable === 0)
                                backend.scanDuplicates();
                            else
                                backend.setSection("duplicates");
                        }
                    }
                    Button {
                        text: qsTr("Clean Up")
                        font.pixelSize: home.width < 820 ? 11 : 13
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.setSection("cleanup")
                    }
                }
            }
        }

        // ------------------------------------------------------- the library
        // One bar for the whole library, each kind of file its own color and
        // width, with the sizes beside it. The quickest way to see what the
        // disk is actually full of.
        Rectangle {
            width: parent.width
            height: 116
            radius: Style.radius
            color: Style.panel

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: qsTr("Your library")
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Text {
                        text: qsTr("%n files", "", backend.totalFiles - backend.appCount) + " · " + backend.sizeText(backend.libraryBytes)
                        font.pixelSize: 11
                        color: home.muted
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: qsTr("What is big →")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: theme.accent
                    }
                }

                // The stacked bar itself, in the corners the desktop rounds to.
                Item {
                    id: bar
                    Layout.fillWidth: true
                    Layout.preferredHeight: 22

                    Row {
                        anchors.fill: parent
                        spacing: 2

                        Repeater {
                            model: backend.storageShelves

                            delegate: Rectangle {
                                required property var modelData
                                width: Math.max(3, (bar.width - 10) * modelData.share)
                                height: bar.height
                                radius: Math.min(4, Style.radius)
                                color: Style.categoryColor(modelData.key)
                                opacity: barHover.hovered ? 1 : 0.85
                                Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                                HoverHandler { id: barHover }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.setSection(modelData.key)
                                }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        onClicked: backend.setSection("storage")
                    }
                }

                // The legend, each kind with what it costs.
                Flow {
                    Layout.fillWidth: true
                    spacing: 14

                    Repeater {
                        model: backend.storageShelves

                        delegate: RowLayout {
                            required property var modelData
                            spacing: 6

                            Rectangle {
                                Layout.preferredWidth: 8
                                Layout.preferredHeight: 8
                                radius: 4
                                Layout.alignment: Qt.AlignVCenter
                                color: Style.categoryColor(modelData.key)
                            }
                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: modelData.label + " " + modelData.sizeText
                                font.pixelSize: 10
                                color: home.muted
                            }
                            MouseArea {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.setSection(modelData.key)
                            }
                        }
                    }
                }
            }


        }

        Text {
            text: qsTr("Your shelves")
            font.pixelSize: 12
            font.weight: Font.DemiBold
            font.letterSpacing: 0.3
            color: theme.foreground
        }

        // One card per kind of file, shrinking to fit a narrow window rather
        // than clipping.
        Grid {
            id: shelves
            width: parent.width
            columns: home.columns
            spacing: 12

            readonly property int cardWidth: Math.floor((width - (columns - 1) * spacing) / columns)

            Repeater {
                model: backend.shelves

                delegate: Rectangle {
                    id: shelf
                    required property var modelData
                    width: shelves.cardWidth
                    height: 88
                    radius: Style.radius
                    color: shelfHover.hovered ? Style.hover : Style.panel
                    Behavior on color { ColorAnimation { duration: 110 } }

                    Rectangle {
                        id: badge
                        width: 40
                        height: 40
                        radius: Math.min(8, Style.radius)
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        color: Qt.rgba(Style.categoryColor(shelf.modelData.key).r,
                                       Style.categoryColor(shelf.modelData.key).g,
                                       Style.categoryColor(shelf.modelData.key).b, 0.18)

                        Glyph {
                            anchors.centerIn: parent
                            name: shelf.modelData.key
                            size: 19
                            color: Style.categoryColor(shelf.modelData.key)
                        }
                    }

                    Column {
                        anchors.left: badge.right
                        anchors.leftMargin: 13
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3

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

                    HoverHandler { id: shelfHover }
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

            RowLayout {
                width: parent.width
                Text {
                    text: qsTr("Recently added")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: theme.foreground
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: qsTr("Recents →")
                    font.pixelSize: 11
                    color: theme.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setSection("recents")
                    }
                }
            }

            ListView {
                width: parent.width
                height: 150
                orientation: ListView.Horizontal
                spacing: 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickDeceleration: 1500
                model: backend.recentFiles

                delegate: Item {
                    id: recent
                    required property var modelData
                    width: 130
                    height: 150

                    Rectangle {
                        width: parent.width
                        height: 112
                        radius: Style.radius
                        color: Style.panel
                        border.width: recentHover.hovered ? 1 : 0
                        border.color: Style.accentHairline

                        Image {
                            anchors.fill: parent
                            source: recent.modelData.thumb
                            sourceSize.width: 260
                            sourceSize.height: 260
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                    Text {
                        anchors.top: parent.top
                        anchors.topMargin: 118
                        width: parent.width
                        text: recent.modelData.name
                        font.pixelSize: 11
                        color: theme.foreground
                        elide: Text.ElideMiddle
                    }
                    Text {
                        anchors.top: parent.top
                        anchors.topMargin: 133
                        width: parent.width
                        text: recent.modelData.kind + " · " + recent.modelData.sizeText
                        font.pixelSize: 10
                        color: home.muted
                    }

                    HoverHandler { id: recentHover }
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

            RowLayout {
                width: parent.width
                Text {
                    text: qsTr("Worth a look")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: theme.foreground
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: qsTr("Clean Up →")
                    font.pixelSize: 11
                    color: theme.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setSection("cleanup")
                    }
                }
            }

            Grid {
                id: cleanupGrid
                width: parent.width
                columns: home.columns > 2 ? 2 : 1
                spacing: 12

                readonly property int cardWidth: Math.floor((width - (columns - 1) * spacing) / columns)

                Repeater {
                    model: backend.cleanup

                    delegate: Rectangle {
                        id: card
                        required property var modelData
                        width: cleanupGrid.cardWidth
                        height: 66
                        radius: Style.radius
                        color: cardHover.hovered ? Style.hover : Style.panel
                        Behavior on color { ColorAnimation { duration: 110 } }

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
                            spacing: 2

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

        Item { width: 1; height: 6 }
    }
}
