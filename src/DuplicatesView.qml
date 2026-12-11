import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// Copies, and photographs that look like the same photograph. One of each
// group is kept; the rest go to the trash together.
Item {
    id: view

    readonly property color muted: Style.secondary

    ListView {
        id: groups
        anchors.fill: parent
        clip: true
        model: backend.duplicateGroups
        spacing: 14
        topMargin: 4
        bottomMargin: 28
        leftMargin: 24
        rightMargin: 24
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        header: Item {
            width: groups.width
            height: backend.duplicateGroups.length > 0 ? 62 : 0

            RowLayout {
                anchors.left: parent.left
                anchors.leftMargin: 24
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 40
                    Layout.preferredHeight: 40
                    radius: Math.min(8, theme.radius)
                    color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
                    Glyph {
                        anchors.centerIn: parent
                        name: "duplicates"
                        size: 19
                        color: theme.accent
                    }
                }

                Column {
                    spacing: 2
                    Text {
                        text: qsTr("%1 to get back").arg(backend.duplicatesTotalText)
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Text {
                        text: qsTr("%n groups", "", backend.duplicateGroups.length)
                        font.pixelSize: 11
                        color: view.muted
                    }
                }
            }
        }

        delegate: Rectangle {
            id: group
            required property var modelData

            width: groups.width - 48
            height: groupColumn.implicitHeight + 32
            radius: Style.radius
            color: Style.panel
            border.width: 1
            border.color: Style.border

            ColumnLayout {
                id: groupColumn
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Text {
                        text: group.modelData.kindLabel
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Text {
                        text: "· " + group.modelData.count + " " + (group.modelData.kind === "similar" ? qsTr("photos") : qsTr("copies"))
                        font.pixelSize: 11
                        color: view.muted
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: qsTr("%1 to get back").arg(group.modelData.sizeText)
                        font.pixelSize: 11
                        color: view.muted
                    }
                    Button {
                        id: trashRest
                        text: qsTr("Trash the rest")
                        font.pixelSize: 11
                        highlighted: true
                        Material.roundedScale: theme.radius
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.trashGroup(group.modelData.group)
                        contentItem: Text {
                            text: trashRest.text
                            font: trashRest.font
                            color: theme.accentForeground
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Repeater {
                        model: group.modelData.files

                        delegate: ColumnLayout {
                            id: copy
                            required property var modelData

                            Layout.fillWidth: true
                            Layout.maximumWidth: 190
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 118
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: copy.modelData.keep ? 2 : 1
                                border.color: copy.modelData.keep ? theme.accent : Style.border
                                clip: true

                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 2
                                    source: copy.modelData.thumb
                                    sourceSize.width: 320
                                    sourceSize.height: 320
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.openPath(copy.modelData.path)
                                }

                                Rectangle {
                                    anchors.top: parent.top
                                    anchors.left: parent.left
                                    anchors.margins: 8
                                    visible: copy.modelData.keep
                                    radius: Math.min(4, theme.radius)
                                    color: theme.accent
                                    width: keepLabel.implicitWidth + 14
                                    height: 20

                                    Text {
                                        id: keepLabel
                                        anchors.centerIn: parent
                                        text: qsTr("Keep")
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: theme.accentForeground
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: copy.modelData.name
                                font.pixelSize: 11
                                color: theme.foreground
                                elide: Text.ElideMiddle
                            }
                            Text {
                                Layout.fillWidth: true
                                text: (copy.modelData.folderName ? copy.modelData.folderName + " · " : "") + copy.modelData.sizeText
                                font.pixelSize: 10
                                color: view.muted
                                elide: Text.ElideMiddle
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Button {
                                    text: copy.modelData.keep ? qsTr("Keeping") : qsTr("Keep")
                                    font.pixelSize: 10
                                    flat: !copy.modelData.keep
                                    Material.roundedScale: theme.radius
                                    focusPolicy: Qt.NoFocus
                                    Layout.fillWidth: true
                                    onClicked: backend.chooseKeep(group.modelData.group, copy.modelData.index)
                                }
                                Button {
                                    text: qsTr("Trash")
                                    font.pixelSize: 10
                                    flat: true
                                    Material.roundedScale: theme.radius
                                    focusPolicy: Qt.NoFocus
                                    Layout.fillWidth: true
                                    enabled: !copy.modelData.keep
                                    onClicked: backend.trashPaths([copy.modelData.path])
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }
                }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: 10
        visible: backend.duplicateGroups.length === 0

        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            name: backend.duplicateBusy ? "clock" : "check_circle"
            size: 34
            color: theme.colors.green || theme.accent
            opacity: 0.85
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: backend.duplicateBusy ? qsTr("Reading every file…") : qsTr("No copies found")
            font.pixelSize: 15
            color: theme.foreground
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: backend.duplicateBusy ? qsTr("Comparing what is inside each file, not only its name") : qsTr("Nothing in your library is there twice")
            font.pixelSize: 12
            color: view.muted
        }
        Button {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !backend.duplicateBusy
            text: qsTr("Look again")
            Material.roundedScale: theme.radius
            focusPolicy: Qt.NoFocus
            onClicked: backend.scanDuplicates()
        }
    }
}
