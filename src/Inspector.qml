import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// Finder & Bloom-inspired Preview & Quick Actions pane: hero preview with
// hover Quick Look trigger, icon+caption action tiles, and a crisp hairline
// information table that follows Omarchy's active theme live.
Rectangle {
    id: inspector

    property var file: backend.current
    signal quickLookAsked()
    signal browseArchiveAsked(string path)
    signal transferAsked()

    color: Style.sunken
    implicitWidth: 296

    readonly property color muted: Style.secondary
    readonly property string preview: file.preview !== undefined ? String(file.preview) : "none"
    readonly property string thumb: file.thumb !== undefined ? String(file.thumb) : ""
    readonly property bool hasThumb: thumb !== ""
    readonly property bool isApp: file.isApp === true
    readonly property bool isDir: file.isDir === true
    readonly property bool isArchive: backend.isArchive(file.path || "")

    // Compact Finder-style Quick Action tile: crisp icon above short label.
    component QuickActionTile: Rectangle {
        id: tile
        required property string label
        required property string icon
        property bool primary: false
        property bool danger: false
        property string tip: ""
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredHeight: 50
        radius: Style.controlRadius
        color: primary ? (tilePointer.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent)
             : danger ? (tilePointer.containsMouse ? Style.dangerSoft : Style.control)
             : (tilePointer.containsMouse ? Style.controlHover : Style.control)
        border.width: primary ? 0 : 1
        border.color: danger && tilePointer.containsMouse ? Style.danger : Style.border
        Behavior on color { ColorAnimation { duration: 100 } }

        Column {
            anchors.centerIn: parent
            spacing: 4

            Glyph {
                anchors.horizontalCenter: parent.horizontalCenter
                name: tile.icon
                size: 15
                color: tile.primary ? theme.accentForeground
                     : tile.danger && tilePointer.containsMouse ? Style.danger : theme.foreground
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tile.label
                font.pixelSize: 10
                font.weight: tile.primary ? Font.DemiBold : Font.Medium
                color: tile.primary ? theme.accentForeground
                     : tile.danger && tilePointer.containsMouse ? Style.danger : Style.secondary
                elide: Text.ElideRight
            }
        }

        ToolTip.visible: tile.tip !== "" && tilePointer.containsMouse
        ToolTip.text: tile.tip
        ToolTip.delay: 450

        MouseArea {
            id: tilePointer
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.clicked()
        }
    }

    Rectangle {
        width: 1
        height: parent.height
        color: Style.hairline
    }

    ScrollView {
        anchors.fill: parent
        anchors.topMargin: 14
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

        ColumnLayout {
            width: inspector.width - 32
            x: 16
            spacing: 14

            // Hero preview frame with floating Quick Look button on hover.
            Rectangle {
                id: previewFrame
                Layout.fillWidth: true
                Layout.preferredHeight: Math.max(156, Math.round((inspector.width - 32) * 0.72))
                radius: Style.radius
                color: Style.panel
                border.width: 1
                border.color: previewHover.hovered ? Style.accentHairline : Style.border
                clip: true
                Behavior on border.color { ColorAnimation { duration: 130 } }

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
                    width: 66
                    height: 66
                    radius: 18
                    color: Style.accentSoft

                    Glyph {
                        anchors.centerIn: parent
                        name: inspector.isDir ? "folder"
                            : inspector.preview === "app" ? "apps"
                            : inspector.preview === "audio" ? "music"
                            : inspector.preview === "video" ? "videos"
                            : inspector.preview === "image" ? "images" : "documents"
                        size: 32
                        color: theme.accent
                    }
                }

                // Subtle Quick Look trigger floating in the corner on hover.
                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 8
                    width: 28
                    height: 28
                    radius: Style.smallRadius
                    color: theme.background
                    border.width: 1
                    border.color: Style.border
                    opacity: previewHover.hovered ? 0.94 : 0
                    visible: opacity > 0 && !inspector.isApp
                    Behavior on opacity { NumberAnimation { duration: 120 } }

                    Glyph {
                        anchors.centerIn: parent
                        name: "eye"
                        size: 14
                        color: theme.foreground
                    }
                }

                HoverHandler { id: previewHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (inspector.isApp)
                            backend.open(backend.selectedIndex);
                        else
                            inspector.quickLookAsked();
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

            // macOS Finder-style Quick Action tiles (one crisp row of 4).
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                QuickActionTile {
                    label: qsTr("Open")
                    icon: "external"
                    primary: true
                    onClicked: backend.open(backend.selectedIndex)
                }
                QuickActionTile {
                    visible: !inspector.isApp
                    label: qsTr("Quick look")
                    icon: "eye"
                    tip: qsTr("Space")
                    onClicked: inspector.quickLookAsked()
                }
                QuickActionTile {
                    visible: inspector.isDir && !inspector.isApp
                    label: qsTr("Terminal")
                    icon: "terminal"
                    tip: qsTr("Open in terminal")
                    onClicked: backend.openTerminal(inspector.file.path || backend.folder)
                }
                QuickActionTile {
                    visible: !inspector.isDir
                    label: qsTr("Folder")
                    icon: "folder"
                    tip: qsTr("Show in folder")
                    onClicked: backend.reveal(backend.selectedIndex)
                }
                QuickActionTile {
                    visible: !inspector.isApp && !backend.inTrash
                    label: qsTr("Trash")
                    icon: "trash"
                    danger: true
                    onClicked: backend.trashPaths(win.pickedPaths())
                }
                QuickActionTile {
                    visible: backend.inTrash
                    label: qsTr("Put back")
                    icon: "back"
                    onClicked: backend.restorePaths([inspector.file.path])
                }
            }

            // Secondary utility strip: Copy, Transfer, Copy path, and contextual Extract/Compress.
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                visible: !inspector.isApp && !backend.inTrash

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Style.smallRadius
                    color: copyHover.containsMouse ? Style.controlHover : Style.control
                    border.width: 1
                    border.color: Style.border
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: qsTr("Copy")
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: theme.foreground
                    }
                    MouseArea {
                        id: copyHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.copyToClipboard(win.pickedPaths())
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Style.smallRadius
                    color: moveHover.containsMouse ? Style.controlHover : Style.control
                    border.width: 1
                    border.color: Style.border
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: qsTr("Transfer…")
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: theme.foreground
                    }
                    MouseArea {
                        id: moveHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: inspector.transferAsked()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Style.smallRadius
                    color: pathHover.containsMouse ? Style.controlHover : Style.control
                    border.width: 1
                    border.color: Style.border
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: qsTr("Path")
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: theme.foreground
                    }
                    MouseArea {
                        id: pathHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.copyPath(inspector.file.path || "")
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: Style.smallRadius
                    color: packHover.containsMouse ? Style.controlHover : Style.control
                    border.width: 1
                    border.color: Style.border
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 6
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: inspector.isArchive ? qsTr("Browse") : qsTr("Compress")
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: theme.foreground
                    }
                    MouseArea {
                        id: packHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (inspector.isArchive)
                                inspector.browseArchiveAsked(inspector.file.path || "");
                            else
                                backend.compressPaths([inspector.file.path]);
                        }
                    }
                }
            }

            // Non-destructive image quick actions (Bloom / Finder style).
            RowLayout {
                Layout.fillWidth: true
                spacing: 5
                visible: inspector.preview === "image" && !inspector.isApp && !backend.inTrash

                Repeater {
                    model: [
                        { key: "rotate", label: qsTr("Rotate") },
                        { key: "webp", label: "WebP" },
                        { key: "png", label: "PNG" },
                        { key: "jpg", label: "JPG" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        radius: Style.smallRadius
                        color: imgActHover.containsMouse ? Style.controlHover : Style.control
                        border.width: 1
                        border.color: Style.border

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: Style.secondary
                        }
                        MouseArea {
                            id: imgActHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const p = inspector.file.path || "";
                                if (modelData.key === "rotate")
                                    backend.rotateImage(p, 90);
                                else
                                    backend.convertImage(p, modelData.key);
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Style.hairline
            }

            Text {
                text: qsTr("INFORMATION")
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
                color: Style.muted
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
