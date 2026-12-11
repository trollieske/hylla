import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// The review behind each card: what the card would take, listed and weighed,
// with the one button that moves it to the trash. Nothing is deleted outright,
// so every one of these is reversible from the trash.
Item {
    id: view

    readonly property color muted: Style.secondary
    readonly property bool anything: backend.cleanup.length > 0 || backend.duplicatesScanned

    Flickable {
        anchors.fill: parent
        visible: view.anything
        clip: true
        contentHeight: column.implicitHeight + 40
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
            id: column
            x: 24
            y: 16
            width: view.width - 48
            spacing: 14

            Repeater {
                model: backend.cleanup

                delegate: Rectangle {
                    id: card
                    required property var modelData

                    width: column.width
                    height: 84
                    radius: Style.radius
                    color: Style.panel
                    border.width: 1
                    border.color: Style.border

                    Glyph {
                        id: cardGlyph
                        name: card.modelData.icon
                        size: 22
                        anchors.left: parent.left
                        anchors.leftMargin: 20
                        anchors.verticalCenter: parent.verticalCenter
                        color: theme.colors.red || theme.accent
                    }

                    Column {
                        anchors.left: cardGlyph.right
                        anchors.leftMargin: 16
                        anchors.right: actions.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            text: card.modelData.title
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            color: theme.foreground
                            elide: Text.ElideRight
                            width: parent.width
                        }
                        Text {
                            text: card.modelData.countText + " · " + card.modelData.sizeText
                            font.pixelSize: 11
                            color: view.muted
                            elide: Text.ElideRight
                            width: parent.width
                        }
                    }

                    Row {
                        id: actions
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Button {
                            text: qsTr("Review")
                            font.pixelSize: 11
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.openCleanup(card.modelData.id)
                        }
                        Button {
                            id: trashAll
                            text: qsTr("Trash all")
                            font.pixelSize: 11
                            highlighted: true
                            Material.roundedScale: theme.radius
                            focusPolicy: Qt.NoFocus
                            onClicked: backend.trashCleanup(card.modelData.id)
                            contentItem: Text {
                                text: trashAll.text
                                font: trashAll.font
                                color: theme.accentForeground
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }
                }
            }

            // Copies are their own page; this card says whether they have been
            // looked for, and opens the page that shows them.
            Rectangle {
                width: column.width
                height: 84
                radius: Style.radius
                color: Style.panel
                border.width: 1
                border.color: Style.border

                Glyph {
                    id: dupGlyph
                    name: "duplicates"
                    size: 22
                    anchors.left: parent.left
                    anchors.leftMargin: 20
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.colors.red || theme.accent
                }
                Column {
                    anchors.left: dupGlyph.right
                    anchors.leftMargin: 16
                    anchors.right: dupAction.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Text {
                        text: qsTr("Duplicates")
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Text {
                        text: !backend.duplicatesScanned ? qsTr("Not looked for yet")
                              : backend.duplicateGroups.length === 0 ? qsTr("No copies found")
                              : qsTr("%1 in copies").arg(backend.duplicatesTotalText)
                        font.pixelSize: 11
                        color: view.muted
                        elide: Text.ElideRight
                        width: parent.width
                    }
                }
                Button {
                    id: dupAction
                    anchors.right: parent.right
                    anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: backend.duplicatesScanned ? qsTr("Review") : qsTr("Look for copies")
                    font.pixelSize: 11
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    onClicked: backend.setSection("duplicates")
                }
            }

            Item { width: 1; height: 8 }
        }
    }

    // Nothing found, and nothing scanned: the page invites the scan rather than
    // showing an empty list.
    Column {
        anchors.centerIn: parent
        spacing: 12
        visible: !view.anything

        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "check_circle"
            size: 34
            color: theme.colors.green || theme.accent
            opacity: 0.85
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Nothing to clear out")
            font.pixelSize: 15
            color: theme.foreground
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(400, view.width - 80)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: qsTr("Old installers, forgotten downloads and screenshots show up here once they age")
            font.pixelSize: 12
            color: view.muted
        }
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Look for copies")
            Material.roundedScale: theme.radius
            focusPolicy: Qt.NoFocus
            onClicked: backend.scanDuplicates()
        }
    }
}
