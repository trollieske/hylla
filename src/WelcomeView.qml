import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// The first thing a new person sees: what this is for, in four sentences, and
// one button. It fades its parts in one after another, slowly, so the app
// opens like a place rather than a dialog.
Item {
    id: welcome

    signal start()

    readonly property color accent: theme.accent
    readonly property int columns: card.width >= 680 ? 3 : 2
    readonly property int tileWidth: (card.width - 56 - (columns - 1) * 14) / columns

    // A slow breath of the accent behind the title, so the screen is alive
    // without moving anything the eye has to track.
    Rectangle {
        id: glow
        width: card.width * 0.9
        height: 260
        anchors.horizontalCenter: card.horizontalCenter
        anchors.top: card.top
        anchors.topMargin: -40
        radius: height / 2
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(welcome.accent.r, welcome.accent.g, welcome.accent.b, 0.30) }
            GradientStop { position: 1; color: "transparent" }
        }
        SequentialAnimation on opacity {
            loops: Animation.Infinite
            NumberAnimation { to: 0.35; duration: 3200; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0.75; duration: 3200; easing.type: Easing.InOutSine }
        }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(760, welcome.width - 60)
        height: Math.min(welcome.height - 60, content.implicitHeight + 56)
        radius: Math.max(20, Style.radius + 6)
        color: theme.background
        border.width: 1
        border.color: Style.hairline
        clip: true

        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: 28
            spacing: 18

            // The name, and what it is for.
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                spacing: 8

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                    radius: 18
                    color: Qt.rgba(welcome.accent.r, welcome.accent.g, welcome.accent.b, 0.18)
                    border.width: 1
                    border.color: Qt.rgba(welcome.accent.r, welcome.accent.g, welcome.accent.b, 0.45)

                    Glyph {
                        anchors.centerIn: parent
                        name: "storage"
                        size: 30
                        color: welcome.accent
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("Hylla")
                    font.pixelSize: 34
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.5
                    color: theme.foreground
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("Your files, on shelves you can see.")
                    font.pixelSize: 14
                    color: Style.secondary
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 520
                    Layout.topMargin: 2
                    visible: welcome.height > 660
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: qsTr("Hylla reads the folders you keep files in and lays them out by what they are — then helps you find one by saying what it is, and lets go of what you no longer need.")
                    font.pixelSize: 12
                    color: Style.muted
                }
            }

            // The four things it does, each said once.
            Grid {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                columns: welcome.columns
                spacing: 14

                Repeater {
                    model: [
                        { icon: "search", title: qsTr("Search in plain words"),
                          line: qsTr("“pdfs from last week over 5 mb”, “writing apps”, “not screenshots”") },
                        { icon: "documents", title: qsTr("Words inside files"),
                          line: qsTr("PDFs, Office documents and screenshots are read on this machine, and searched") },
                        { icon: "storage", title: qsTr("Storage map"),
                          line: qsTr("Every file a rectangle of its true size, colored by kind, biggest first") },
                        { icon: "duplicates", title: qsTr("Copies and clutter"),
                          line: qsTr("Duplicates, old installers and forgotten downloads, reviewed before they go") },
                        { icon: "apps", title: qsTr("Shelves and apps"),
                          line: qsTr("A shelf for every kind of file, and the applications this machine can launch") },
                        { icon: "check_circle", title: qsTr("Yours alone"),
                          line: qsTr("No account, no uploads. Everything moves to the trash, so it can come back") }
                    ]

                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        required property int index

                        width: welcome.tileWidth
                        height: 88
                        radius: 14
                        color: Style.panel
                        border.width: 1
                        border.color: Style.hairline
                        opacity: 0
                        y: 10

                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 12

                            Rectangle {
                                Layout.alignment: Qt.AlignTop
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                radius: 10
                                color: Qt.rgba(welcome.accent.r, welcome.accent.g, welcome.accent.b, 0.16)
                                Glyph {
                                    anchors.centerIn: parent
                                    name: tile.modelData.icon
                                    size: 17
                                    color: welcome.accent
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignTop
                                spacing: 3

                                Text {
                                    Layout.fillWidth: true
                                    text: tile.modelData.title
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: theme.foreground
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: tile.modelData.line
                                    font.pixelSize: 10
                                    color: Style.secondary
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        // Each tile arrives on its own, a beat after the one before.
                        // Each tile arrives on its own, a beat after the one before.
                        Behavior on opacity { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                        Timer {
                            interval: 220 + tile.index * 100
                            running: true
                            onTriggered: tile.opacity = 1
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 4
                spacing: 16

                Text {
                    text: qsTr("Press ? for every shortcut")
                    font.pixelSize: 10
                    color: Style.muted
                }
                Item { Layout.fillWidth: true }
                Button {
                    id: startButton
                    text: qsTr("Start looking")
                    highlighted: true
                    font.pixelSize: 12
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    onClicked: welcome.start()
                    contentItem: Text {
                        text: startButton.text
                        font: startButton.font
                        color: theme.accentForeground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        opacity: 0
    }

    // The whole card arrives with the app.
    NumberAnimation {
        id: cardOpacity
        target: card
        property: "opacity"
        from: 0
        to: 1
        duration: 380
        easing.type: Easing.OutCubic
    }

    Component.onCompleted: cardOpacity.start()
}
