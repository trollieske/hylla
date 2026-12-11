import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// The file in front of you: a bigger look at it, what it is, where it came
// from and what it weighs.
Rectangle {
    id: inspector

    property var file: backend.current

    color: theme.background
    implicitWidth: 300

    readonly property color muted: Style.secondary
    readonly property string preview: file.preview !== undefined ? String(file.preview) : "none"
    readonly property string thumb: file.thumb !== undefined ? String(file.thumb) : ""
    readonly property bool hasThumb: thumb !== ""
    readonly property bool isApp: file.isApp === true

    Rectangle {
        width: 1
        height: parent.height
        color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.06)
    }

    ScrollView {
        anchors.fill: parent
        anchors.topMargin: 4
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: inspector.width - 32
            x: 16
            spacing: 14

            // A bigger look at the file, and its name under it.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(160, Math.round((inspector.width - 32) * 0.78))
                radius: theme.radius
                color: Style.panel
                clip: true

                Image {
                    id: big
                    anchors.fill: parent
                    source: inspector.hasThumb ? inspector.thumb : ""
                    sourceSize.width: 600
                    sourceSize.height: 600
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    visible: status === Image.Ready
                }

                Glyph {
                    anchors.centerIn: parent
                    visible: !big.visible
                    name: inspector.file.isDir ? "folder"
                        : inspector.preview === "app" ? "apps"
                        : inspector.preview === "audio" ? "music"
                        : inspector.preview === "video" ? "videos"
                        : inspector.preview === "image" ? "images" : "documents"
                    size: 46
                    color: inspector.muted
                    opacity: 0.8
                }
            }

            Text {
                Layout.fillWidth: true
                text: inspector.file.name || ""
                font.pixelSize: 15
                font.weight: Font.DemiBold
                color: theme.foreground
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                maximumLineCount: 3
                elide: Text.ElideRight
            }

            Text {
                Layout.fillWidth: true
                text: [inspector.file.kind, inspector.file.sizeText].filter(function (part) { return part; }).join(" · ")
                font.pixelSize: 11
                color: inspector.muted
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Button {
                    text: qsTr("Open")
                    font.pixelSize: 11
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    Layout.fillWidth: true
                    onClicked: backend.open(backend.selectedIndex)
                }
                Button {
                    text: qsTr("Show in folder")
                    font.pixelSize: 11
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    Layout.fillWidth: true
                    onClicked: backend.reveal(backend.selectedIndex)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: !inspector.isApp

                Button {
                    text: qsTr("Copy")
                    font.pixelSize: 11
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    Layout.fillWidth: true
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Copy the file, ready to paste")
                    onClicked: backend.copyPaths([inspector.file.path])
                }
                Button {
                    text: qsTr("Path")
                    font.pixelSize: 11
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    Layout.fillWidth: true
                    ToolTip.visible: hovered
                    ToolTip.text: qsTr("Copy the full path")
                    onClicked: backend.copyPath(inspector.file.path || "")
                }
                Button {
                    // In the trash the only move left is back out of it.
                    visible: backend.inTrash
                    text: qsTr("Put back")
                    font.pixelSize: 11
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    Layout.fillWidth: true
                    onClicked: backend.restorePaths([inspector.file.path])
                }
                Button {
                    // An installed application is not the user's file to move:
                    // it is uninstalled, not trashed.
                    visible: !inspector.isApp && !backend.inTrash
                    text: qsTr("Trash")
                    font.pixelSize: 11
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    Layout.fillWidth: true
                    onClicked: backend.trashPaths([inspector.file.path])
                }
            }

            // The details, one line each, only the ones that have an answer.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 9

                Repeater {
                    model: {
                        var rows = [];
                        if (inspector.isApp) {
                            if (inspector.file.comment)
                                rows.push([qsTr("What it is"), inspector.file.comment]);
                            if (inspector.file.command)
                                rows.push([qsTr("Command"), inspector.file.command]);
                            rows.push([qsTr("Desktop file"), inspector.file.path || ""]);
                            return rows;
                        }
                        if (inspector.file.children !== undefined)
                            rows.push([qsTr("Contains"), qsTr("%n items", "", inspector.file.children)]);
                        if (inspector.file.dimensions)
                            rows.push([qsTr("Size in pixels"), inspector.file.dimensions]);
                        if (inspector.file.duration)
                            rows.push([qsTr("Length"), inspector.file.duration]);
                        if (inspector.file.format)
                            rows.push([qsTr("Format"), inspector.file.format]);
                        rows.push([qsTr("Changed"), inspector.file.modifiedText || ""]);
                        rows.push([qsTr("Added"), inspector.file.addedText || ""]);
                        if (inspector.file.source)
                            rows.push([qsTr("Downloaded from"), inspector.file.source]);
                        if (inspector.file.folder)
                            rows.push([qsTr("Folder"), inspector.file.folder]);
                        return rows;
                    }

                    delegate: ColumnLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: modelData[0]
                            font.pixelSize: 10
                            font.letterSpacing: 0.6
                            color: inspector.muted
                        }
                        Text {
                            Layout.fillWidth: true
                            text: modelData[1]
                            font.pixelSize: 12
                            color: theme.foreground
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        }
                    }
                }
            }

            // What is written inside a picture, read on this machine.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 150
                visible: inspector.file.fileText !== undefined
                radius: Style.radius
                color: Style.panel

                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 4

                    Text {
                        text: qsTr("Words inside this file")
                        font.pixelSize: 10
                        font.letterSpacing: 0.6
                        color: Style.muted
                    }
                    Flickable {
                        width: parent.width
                        height: parent.height - 18
                        clip: true
                        contentHeight: imageWords.implicitHeight
                        boundsBehavior: Flickable.StopAtBounds

                        Text {
                            id: imageWords
                            width: parent.width
                            text: inspector.file.fileText || ""
                            font.pixelSize: 11
                            color: Style.secondary
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        }
                    }
                }
            }

            // A text file shows the beginning of itself.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                visible: inspector.preview === "text" && inspector.file.text
                radius: theme.radius
                color: Style.panel

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 10
                    clip: true
                    contentHeight: snippet.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    Text {
                        id: snippet
                        width: parent.width
                        text: inspector.file.text || ""
                        font.pixelSize: 11
                        font.family: "monospace"
                        color: theme.foreground
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    }
                }
            }

            Item { Layout.preferredHeight: 8 }
        }
    }
}
