import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// The file in front of you: framed preview, compact Finder-style action pills,
// and a hairline-separated information table that adapts live to Omarchy's theme.
Rectangle {
    id: inspector

    property var file: backend.current

    color: Style.sunken
    implicitWidth: 296

    readonly property color muted: Style.secondary
    readonly property string preview: file.preview !== undefined ? String(file.preview) : "none"
    readonly property string thumb: file.thumb !== undefined ? String(file.thumb) : ""
    readonly property bool hasThumb: thumb !== ""
    readonly property bool isApp: file.isApp === true

    component ActionPill: Rectangle {
        id: pill
        required property string label
        property string icon: ""
        property bool primary: false
        property bool danger: false
        property string tip: ""
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 32
        radius: Style.controlRadius
        color: primary ? (pillPointer.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent)
             : danger ? (pillPointer.containsMouse ? Style.dangerSoft : Style.control)
             : (pillPointer.containsMouse ? Style.controlHover : Style.control)
        border.width: primary ? 0 : 1
        border.color: danger && pillPointer.containsMouse ? Style.danger : Style.border
        Behavior on color { ColorAnimation { duration: 100 } }

        Row {
            anchors.centerIn: parent
            spacing: 5

            Glyph {
                visible: pill.icon !== ""
                anchors.verticalCenter: parent.verticalCenter
                name: pill.icon
                size: 13
                color: pill.primary ? theme.accentForeground
                     : pill.danger && pillPointer.containsMouse ? Style.danger : Style.secondary
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: pill.label
                font.pixelSize: 11
                font.weight: pill.primary ? Font.DemiBold : Font.Medium
                color: pill.primary ? theme.accentForeground
                     : pill.danger && pillPointer.containsMouse ? Style.danger : theme.foreground
            }
        }

        ToolTip.visible: pill.tip !== "" && pillPointer.containsMouse
        ToolTip.text: pill.tip
        ToolTip.delay: 500

        MouseArea {
            id: pillPointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }

    Rectangle {
        width: 1
        height: parent.height
        color: Style.hairline
    }

    ScrollView {
        anchors.fill: parent
        anchors.topMargin: 12
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: inspector.width - 32
            x: 16
            spacing: 14

            // Framed preview surface with clean inner breathing room.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(156, Math.round((inspector.width - 32) * 0.72))
                radius: Style.radius
                color: Style.panel
                border.width: 1
                border.color: Style.border
                clip: true

                Image {
                    id: big
                    anchors.fill: parent
                    anchors.margins: 10
                    source: inspector.hasThumb ? inspector.thumb : ""
                    sourceSize.width: 600
                    sourceSize.height: 600
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    visible: status === Image.Ready
                }

                Rectangle {
                    anchors.centerIn: parent
                    visible: !big.visible
                    width: 68
                    height: 68
                    radius: 18
                    color: Style.accentSoft

                    Glyph {
                        anchors.centerIn: parent
                        name: inspector.file.isDir ? "folder"
                            : inspector.preview === "app" ? "apps"
                            : inspector.preview === "audio" ? "music"
                            : inspector.preview === "video" ? "videos"
                            : inspector.preview === "image" ? "images" : "documents"
                        size: 34
                        color: theme.accent
                    }
                }
            }

            // Title & kind/size subtitle.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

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
                    color: Style.muted
                }
            }

            // Primary actions row.
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                ActionPill {
                    label: qsTr("Open")
                    primary: true
                    onClicked: backend.open(backend.selectedIndex)
                }
                ActionPill {
                    label: qsTr("Show in folder")
                    onClicked: backend.reveal(backend.selectedIndex)
                }
            }

            // Secondary actions row.
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: !inspector.isApp

                ActionPill {
                    label: qsTr("Copy")
                    tip: qsTr("Copy the file, ready to paste")
                    onClicked: backend.copyPaths([inspector.file.path])
                }
                ActionPill {
                    label: qsTr("Path")
                    tip: qsTr("Copy the full path")
                    onClicked: backend.copyPath(inspector.file.path || "")
                }
                ActionPill {
                    visible: backend.inTrash
                    label: qsTr("Put back")
                    onClicked: backend.restorePaths([inspector.file.path])
                }
                ActionPill {
                    visible: !inspector.isApp && !backend.inTrash
                    label: qsTr("Trash")
                    danger: true
                    onClicked: backend.trashPaths([inspector.file.path])
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Style.hairline
            }

            // macOS Finder-style hairline information table.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Repeater {
                    model: {
                        var rows = [];
                        if (inspector.isApp) {
                            if (inspector.file.comment)
                                rows.push([qsTr("What it is"), inspector.file.comment, true]);
                            if (inspector.file.command)
                                rows.push([qsTr("Command"), inspector.file.command, true]);
                            rows.push([qsTr("Desktop file"), inspector.file.path || "", true]);
                            return rows;
                        }
                        if (inspector.file.children !== undefined)
                            rows.push([qsTr("Contains"), qsTr("%n items", "", inspector.file.children), false]);
                        if (inspector.file.dimensions)
                            rows.push([qsTr("Size in pixels"), inspector.file.dimensions, false]);
                        if (inspector.file.duration)
                            rows.push([qsTr("Length"), inspector.file.duration, false]);
                        if (inspector.file.format)
                            rows.push([qsTr("Format"), inspector.file.format, false]);
                        rows.push([qsTr("Changed"), inspector.file.modifiedText || "", false]);
                        rows.push([qsTr("Added"), inspector.file.addedText || "", false]);
                        if (inspector.file.source)
                            rows.push([qsTr("Downloaded from"), inspector.file.source, false]);
                        if (inspector.file.folder)
                            rows.push([qsTr("Folder"), inspector.file.folder, true]);
                        return rows;
                    }

                    delegate: Item {
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: modelData[2] ? stackedCol.implicitHeight + 14 : 28

                        // Stacked layout for long paths/descriptions.
                        ColumnLayout {
                            id: stackedCol
                            visible: modelData[2]
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2

                            Text {
                                Layout.fillWidth: true
                                text: modelData[0]
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: Style.muted
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData[1]
                                font.pixelSize: 11
                                color: theme.foreground
                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            }
                        }

                        // Compact key-value row for short metadata.
                        RowLayout {
                            visible: !modelData[2]
                            anchors.fill: parent
                            spacing: 8

                            Text {
                                text: modelData[0]
                                font.pixelSize: 11
                                color: Style.muted
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                Layout.maximumWidth: inspector.width * 0.56
                                text: modelData[1]
                                font.pixelSize: 11
                                font.weight: Font.Medium
                                color: theme.foreground
                                elide: Text.ElideMiddle
                                horizontalAlignment: Text.AlignRight
                            }
                        }

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Style.hairline
                            opacity: 0.65
                        }
                    }
                }
            }

            // OCR / extracted words inside a picture, PDF or office document
            // (plain text files already show their full preview right below).
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 150
                visible: inspector.file.fileText !== undefined && inspector.preview !== "text"
                radius: Style.radius
                color: Style.panel
                border.width: 1
                border.color: Style.border

                Column {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 5

                    Text {
                        text: qsTr("Words inside this file")
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.5
                        color: Style.muted
                    }
                    Flickable {
                        width: parent.width
                        height: parent.height - 20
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

            // Text file snippet preview.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 220
                visible: inspector.preview === "text" && inspector.file.text
                radius: Style.radius
                color: Style.panel
                border.width: 1
                border.color: Style.border

                Flickable {
                    anchors.fill: parent
                    anchors.margins: 12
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

            Item { Layout.preferredHeight: 12 }
        }
    }
}
