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
        y: 16
        width: home.width - 48
        spacing: 22

        // A line, not a card: what the library is, and what is left to do
        // about it. The big clean-up card this used to be said less and took
        // a third of the screen; the cards themselves are one click away.
        RowLayout {
            width: parent.width
            spacing: 10

            Text {
                text: qsTr("%n files", "", backend.totalFiles - backend.appCount) + " · " + backend.sizeText(backend.libraryBytes)
                font.pixelSize: 11
                color: home.muted
            }
            Text {
                text: "· " + qsTr("%1 free of %2").arg(backend.sizeText(backend.diskFree)).arg(backend.sizeText(backend.diskTotal))
                font.pixelSize: 11
                color: home.muted
            }

            Item { Layout.fillWidth: true }

            // What the last clean up actually freed, for a while.
            Rectangle {
                visible: home.showFreed && backend.lastFreedBytes > 0
                Layout.preferredHeight: 20
                Layout.preferredWidth: freedLabel.implicitWidth + 16
                radius: 10
                color: Qt.rgba(Style.categoryColor("documents").r, Style.categoryColor("documents").g,
                               Style.categoryColor("documents").b, 0.20)
                Text {
                    id: freedLabel
                    anchors.centerIn: parent
                    text: qsTr("%1 back").arg(backend.lastFreedText)
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: theme.foreground
                }
            }

            RowLayout {
                spacing: 6
                visible: backend.duplicatesScanned && backend.reclaimable === 0
                Glyph {
                    name: "check_circle"
                    size: 13
                    color: Style.categoryColor("documents")
                }
                Text {
                    text: qsTr("Everything is tidy")
                    font.pixelSize: 11
                    color: theme.foreground
                }
            }

            RowLayout {
                spacing: 6
                visible: backend.reclaimable > 0
                Text {
                    text: qsTr("%1 to get back").arg(backend.reclaimableText)
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: theme.foreground
                }
                Text {
                    text: qsTr("Review →")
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

            RowLayout {
                spacing: 6
                visible: !backend.duplicatesScanned
                Text {
                    text: qsTr("Look for copies")
                    font.pixelSize: 11
                    color: theme.accent
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setSection("duplicates")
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
            height: 118
            radius: Style.radius
            color: Style.panel
            border.width: 1
            border.color: Style.border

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
                    Item { Layout.fillWidth: true }
                    // A door into the storage map, and it looks like one.
                    Text {
                        id: storageLink
                        text: qsTr("Storage map →")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: storageLinkHover.containsMouse ? theme.foreground : theme.accent
                        Behavior on color { ColorAnimation { duration: 100 } }
                        MouseArea {
                            id: storageLinkHover
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.setSection("storage")
                        }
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
                    // The card keeps one color. What changes on hover is a
                    // translucent sheet over it, faded in — an opaque color
                    // turning into a see-through one is what used to blink.
                    color: Style.panel
                    border.width: 1
                    border.color: shelfPointer.containsMouse ? Style.accentHairline : Style.border
                    scale: shelfPointer.containsMouse ? 1.012 : 1
                    Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    Rectangle {
                        anchors.fill: parent
                        radius: shelf.radius
                        color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.05)
                        opacity: shelfPointer.containsMouse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    }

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
                        scale: shelfPointer.containsMouse ? 1.05 : 1
                        Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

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
                            color: shelfPointer.containsMouse ? Style.secondary : home.muted
                            Behavior on color { ColorAnimation { duration: 170 } }
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    // Subtle chevron reveals on hover like macOS Settings cards.
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        text: "›"
                        font.pixelSize: 16
                        color: Style.muted
                        opacity: shelfPointer.containsMouse ? 0.9 : 0.28
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                    }

                    // The pointer's own answer, so two cards can never both
                    // be lit while the mouse crosses the gap between them.
                    MouseArea {
                        id: shelfPointer
                        anchors.fill: parent
                        hoverEnabled: true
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
                        border.width: 1
                        border.color: recentPointer.containsMouse ? Style.accentHairline : Style.border
                        clip: true
                        Behavior on border.color { ColorAnimation { duration: 160 } }

                        Image {
                            id: recentImg
                            anchors.fill: parent
                            anchors.margins: 4
                            source: recent.modelData.thumb
                            sourceSize.width: 260
                            sourceSize.height: 260
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            smooth: true
                            visible: status === Image.Ready
                        }

                        Glyph {
                            anchors.centerIn: parent
                            visible: !recentImg.visible
                            name: recent.modelData.kind === "MP3" || recent.modelData.kind === "FLAC" || recent.modelData.kind === "WAV" || recent.modelData.kind === "M4A" ? "music"
                                : recent.modelData.kind === "MP4" || recent.modelData.kind === "MKV" || recent.modelData.kind === "MOV" ? "videos"
                                : "documents"
                            size: 28
                            color: Style.secondary
                            opacity: 0.75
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

                    MouseArea {
                        id: recentPointer
                        anchors.fill: parent
                        hoverEnabled: true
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
                        color: Style.panel
                        border.width: 1
                        border.color: cardPointer.containsMouse ? Style.accentHairline : Style.border
                        Behavior on border.color { ColorAnimation { duration: 150 } }

                        Rectangle {
                            anchors.fill: parent
                            radius: card.radius
                            color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.05)
                            opacity: cardPointer.containsMouse ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                        }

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

                        MouseArea {
                            id: cardPointer
                            anchors.fill: parent
                            hoverEnabled: true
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
