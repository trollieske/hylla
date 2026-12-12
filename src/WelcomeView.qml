import QtQuick
import QtQuick.Layouts

import "style"

// Up-to-date interactive welcome showcase: highlights Hylla's five core
// strengths visually (Columns & Split View, M.2 NVMe My Computer, Cloud &
// Tailnet, Instant Local Search & OCR, and Safe Clean Up), follows Omarchy's
// theme live, and uses zero idle animations.
Item {
    id: welcome

    signal start()
    signal openFolder()

    property int activeFeature: 0

    readonly property var features: [
        {
            icon: "columns",
            color: theme.accent,
            title: qsTr("Columns, tabs & split view"),
            summary: qsTr("Finder-style columns, browser tabs (Ctrl+T), dual-pane split (Ctrl+Alt+N), marquee select & Command Palette.")
        },
        {
            icon: "disk",
            color: Style.categoryColor("images"),
            title: qsTr("My Computer & M.2 drives"),
            summary: qsTr("Live storage overview, M.2 NVMe disk cards, editable Path Bar (Ctrl+L) and full Settings (Ctrl+,).")
        },
        {
            icon: "cloud",
            color: Style.categoryColor("music"),
            title: qsTr("Cloud, Tailnet & Network"),
            summary: qsTr("Opt-in support for Dropbox, Nextcloud, OneDrive, Google Drive, Proton, iCloud, rclone, Tailscale & SMB/SFTP.")
        },
        {
            icon: "search",
            color: Style.categoryColor("documents"),
            title: qsTr("Instant local search & OCR"),
            summary: qsTr("Ask in plain English or Norwegian — searches names, PDFs, Office docs and screenshots locally in milliseconds.")
        },
        {
            icon: "cleanup",
            color: Style.categoryColor("videos"),
            title: qsTr("Safe clean up & duplicates"),
            summary: qsTr("Disk treemap mosaic and smart duplicate finder that never deletes outright — everything stays trash-safe.")
        }
    ]

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(860, welcome.width - 48)
        height: Math.min(welcome.height - 48, 600)
        radius: Math.max(18, Style.radius + 6)
        color: theme.background
        border.width: 1
        border.color: Style.border
        clip: true
        opacity: 0
        scale: 0.97

        // Subtle static ambient accent wash at the top (zero continuous redraw).
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 1
            height: 150
            radius: card.radius - 1
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, theme.light ? 0.09 : 0.13) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 26
            spacing: 18

            // Stylish brand hero lockup.
            RowLayout {
                Layout.fillWidth: true
                spacing: 15

                Image {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    source: "qrc:/hylla.svg"
                    sourceSize.width: 112
                    sourceSize.height: 112
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Row {
                        spacing: 6
                        Text {
                            text: "HYLLA"
                            font.pixelSize: 22
                            font.weight: Font.Bold
                            font.letterSpacing: 3.4
                            color: theme.foreground
                        }
                        Rectangle {
                            width: 6
                            height: 6
                            radius: 3
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 5
                            color: theme.accent
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Your files, drives and cloud — fast, local, and crafted for Omarchy.")
                        font.pixelSize: 12
                        color: Style.secondary
                        elide: Text.ElideRight
                    }
                }
            }

            // Interactive 5-pillar showcase.
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16

                ColumnLayout {
                    Layout.minimumWidth: 280
                    Layout.preferredWidth: 325
                    Layout.maximumWidth: 340
                    Layout.fillHeight: true
                    spacing: 6

                    Repeater {
                        model: welcome.features

                        delegate: Rectangle {
                            id: pill
                            required property var modelData
                            required property int index

                            readonly property bool selected: welcome.activeFeature === pill.index

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Style.controlRadius
                            color: pill.selected ? Style.selection
                                 : pillMouse.containsMouse ? Style.hover : Style.panel
                            border.width: 1
                            border.color: pill.selected ? Style.accentHairline : Style.border
                            Behavior on color { ColorAnimation { duration: 110 } }
                            Behavior on border.color { ColorAnimation { duration: 110 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 11
                                anchors.rightMargin: 11
                                anchors.topMargin: 8
                                anchors.bottomMargin: 8
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    radius: 8
                                    color: Qt.rgba(pill.modelData.color.r, pill.modelData.color.g, pill.modelData.color.b, 0.18)

                                    Glyph {
                                        anchors.centerIn: parent
                                        name: pill.modelData.icon
                                        size: 15
                                        color: pill.modelData.color
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    Text {
                                        Layout.fillWidth: true
                                        text: pill.modelData.title
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: theme.foreground
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: pill.modelData.summary
                                        font.pixelSize: 10
                                        color: Style.secondary
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 2
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                id: pillMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: welcome.activeFeature = pill.index
                            }
                        }
                    }
                }

                // Live visual mini-stage.
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: Style.radius
                    color: Style.sunken
                    border.width: 1
                    border.color: Style.border
                    clip: true

                    StackLayout {
                        id: stage
                        anchors.fill: parent
                        anchors.margins: 16
                        currentIndex: welcome.activeFeature

                        onCurrentIndexChanged: stageFade.restart()
                        NumberAnimation {
                            id: stageFade
                            target: stage
                            property: "opacity"
                            from: 0.25
                            to: 1
                            duration: 150
                            easing.type: Easing.OutCubic
                        }

                        // Stage 0: Columns + Tabs + Split View.
                        ColumnLayout {
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: 1
                                border.color: Style.border

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 0

                                    Column {
                                        Layout.preferredWidth: 118
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        padding: 8
                                        spacing: 4

                                        Rectangle {
                                            width: parent.width - 16; height: 22; radius: 5
                                            color: Style.selection
                                            Text { anchors.verticalCenter: parent.verticalCenter; x: 8; text: "Documents ›"; font.pixelSize: 10; font.weight: Font.DemiBold; color: theme.foreground }
                                        }
                                        Rectangle {
                                            width: parent.width - 16; height: 22; radius: 5; color: "transparent"
                                            Text { anchors.verticalCenter: parent.verticalCenter; x: 8; text: "Downloads ›"; font.pixelSize: 10; color: Style.secondary }
                                        }
                                        Rectangle {
                                            width: parent.width - 16; height: 22; radius: 5; color: "transparent"
                                            Text { anchors.verticalCenter: parent.verticalCenter; x: 8; text: "Pictures ›"; font.pixelSize: 10; color: Style.secondary }
                                        }
                                    }

                                    Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Style.hairline }

                                    Column {
                                        Layout.preferredWidth: 118
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        padding: 8
                                        spacing: 4

                                        Rectangle {
                                            width: parent.width - 16; height: 22; radius: 5
                                            color: theme.accent
                                            Text { anchors.verticalCenter: parent.verticalCenter; x: 8; text: "report.pdf"; font.pixelSize: 10; font.weight: Font.DemiBold; color: theme.accentForeground }
                                        }
                                        Rectangle {
                                            width: parent.width - 16; height: 22; radius: 5; color: "transparent"
                                            Text { anchors.verticalCenter: parent.verticalCenter; x: 8; text: "budget.csv"; font.pixelSize: 10; color: Style.secondary }
                                        }
                                        Rectangle {
                                            width: parent.width - 16; height: 22; radius: 5; color: "transparent"
                                            Text { anchors.verticalCenter: parent.verticalCenter; x: 8; text: "Archive ›"; font.pixelSize: 10; color: Style.secondary }
                                        }
                                    }

                                    Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: Style.hairline }

                                    Column {
                                        Layout.preferredWidth: 96
                                        Layout.fillHeight: true
                                        padding: 10
                                        spacing: 6

                                        Rectangle {
                                            width: 76; height: 56; radius: 8
                                            color: Style.panel
                                            border.width: 1; border.color: Style.border
                                            Glyph { anchors.centerIn: parent; name: "documents"; size: 22; color: theme.accent }
                                        }
                                        Text { text: "report.pdf"; font.pixelSize: 10; font.weight: Font.DemiBold; color: theme.foreground }
                                        Text { text: "PDF · 2.4 MB"; font.pixelSize: 9; color: Style.muted }
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: [
                                        "Ctrl+1/2/3  " + qsTr("Views"),
                                        "Ctrl+T  " + qsTr("Tabs"),
                                        "Ctrl+Alt+N  " + qsTr("Split pane"),
                                        "Ctrl+Shift+P  " + qsTr("Commands")
                                    ]
                                    delegate: Rectangle {
                                        required property string modelData
                                        height: 24
                                        width: badgeTxt.implicitWidth + 16
                                        radius: Style.chipRadius
                                        color: Style.control
                                        border.width: 1
                                        border.color: Style.border
                                        Text {
                                            id: badgeTxt
                                            anchors.centerIn: parent
                                            text: modelData
                                            font.pixelSize: 10
                                            color: Style.secondary
                                        }
                                    }
                                }
                            }
                        }

                        // Stage 1: My Computer + M.2 NVMe hardware disk preview.
                        ColumnLayout {
                            spacing: 12

                            // Miniature M.2 NVMe drive card
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 112

                                Item {
                                    id: miniConn
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 15
                                    height: 82

                                    Rectangle {
                                        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                        height: 52; radius: 3; color: "#181A20"
                                        Column {
                                            anchors.centerIn: parent; spacing: 4
                                            Repeater { model: 5; Rectangle { width: 10; height: 3; radius: 1; color: "#E5B94C" } }
                                        }
                                    }
                                    Rectangle {
                                        anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                                        height: 20; radius: 3; color: "#181A20"
                                        Column {
                                            anchors.centerIn: parent; spacing: 4
                                            Repeater { model: 2; Rectangle { width: 10; height: 3; radius: 1; color: "#E5B94C" } }
                                        }
                                    }
                                }

                                Rectangle {
                                    anchors.left: miniConn.right; anchors.leftMargin: -2
                                    anchors.right: parent.right; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    radius: Style.radius
                                    color: theme.background
                                    border.width: 1
                                    border.color: Style.accentHairline
                                    clip: true

                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 10

                                        RowLayout {
                                            Layout.fillWidth: true
                                            Text { text: qsTr("File system"); font.pixelSize: 13; font.weight: Font.DemiBold; color: theme.foreground }
                                            Rectangle {
                                                Layout.preferredHeight: 16; Layout.preferredWidth: 54; radius: 4
                                                color: Style.control; border.width: 1; border.color: Style.hairline
                                                Text { anchors.centerIn: parent; text: "M.2 NVMe"; font.pixelSize: 8; font.family: "monospace"; color: Style.secondary }
                                            }
                                            Item { Layout.fillWidth: true }
                                            Text { text: "22%"; font.pixelSize: 12; font.family: "monospace"; font.weight: Font.DemiBold; color: theme.accent }
                                        }

                                        RowLayout {
                                            Layout.fillWidth: true; Layout.preferredHeight: 14; spacing: 3
                                            Repeater {
                                                model: 12
                                                Rectangle {
                                                    required property int index
                                                    Layout.fillWidth: true; Layout.fillHeight: true; radius: 3
                                                    color: index < 3 ? theme.accent : Style.control
                                                }
                                            }
                                        }

                                        Text { text: "399 GB free of 510 GB"; font.pixelSize: 10; color: Style.muted }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: 1
                                border.color: Style.border

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 8

                                    Text {
                                        text: qsTr("Tailor everything in Settings (Ctrl+,)")
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: theme.foreground
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Choose your default view, card size, path bar, spring-loaded folders, optional network/cloud integrations — and even Hollywood Mode (Ctrl+Shift+H) for fun.")
                                        font.pixelSize: 11
                                        color: Style.secondary
                                        wrapMode: Text.Wrap
                                    }
                                    Item { Layout.fillHeight: true }
                                }
                            }
                        }

                        // Stage 2: Cloud, Tailnet & Network showcase.
                        ColumnLayout {
                            spacing: 12

                            Text {
                                text: qsTr("Supported cloud & network storage")
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: theme.foreground
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 7

                                Repeater {
                                    model: ["Dropbox", "Nextcloud", "OneDrive", "Google Drive", "Proton Drive", "iCloud", "pCloud", "Syncthing", "rclone", "Tailscale Tailnet", "SMB / Windows", "SFTP", "WebDAV", "FTP"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        height: 26
                                        width: wcTxt.implicitWidth + 18
                                        radius: Style.chipRadius
                                        color: Style.accentSoft
                                        border.width: 1
                                        border.color: Style.accentHairline
                                        Text {
                                            id: wcTxt
                                            anchors.centerIn: parent
                                            text: modelData
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            color: theme.foreground
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: 1
                                border.color: Style.border

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 6

                                    Text {
                                        text: qsTr("Zero clutter by default")
                                        font.pixelSize: 12
                                        font.weight: Font.DemiBold
                                        color: theme.foreground
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Every network, Tailnet and cloud integration is off until you turn it on in Settings → Network & Cloud. Press Ctrl+K anytime to connect straight to a server.")
                                        font.pixelSize: 11
                                        color: Style.secondary
                                        wrapMode: Text.Wrap
                                    }
                                    Item { Layout.fillHeight: true }
                                }
                            }
                        }

                        // Stage 3: Instant local search & OCR.
                        ColumnLayout {
                            spacing: 10

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: 1.5
                                border.color: theme.accent

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Glyph { name: "search"; size: 14; color: theme.accent }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("pdfs from last week over 2 mb")
                                        font.pixelSize: 11
                                        color: theme.foreground
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            Flow {
                                Layout.fillWidth: true
                                spacing: 6

                                Repeater {
                                    model: [qsTr("PDF"), qsTr("Last week"), "> 2 MB", qsTr("Inside text & OCR")]
                                    delegate: Rectangle {
                                        required property string modelData
                                        height: 24
                                        width: chipTxt.implicitWidth + 16
                                        radius: Style.chipRadius
                                        color: Style.accentSoft
                                        border.width: 1
                                        border.color: Style.accentHairline
                                        Text {
                                            id: chipTxt
                                            anchors.centerIn: parent
                                            text: modelData
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                            color: theme.foreground
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: 1
                                border.color: Style.border

                                Column {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 6

                                    Repeater {
                                        model: [
                                            { name: "board-deck-q4.pdf", meta: "Documents · 4.3 MB" },
                                            { name: "lease-agreement.pdf", meta: "Documents · 3.0 MB" },
                                            { name: "wifi-screenshot.png", meta: "Screenshots · OCR match" }
                                        ]
                                        delegate: Rectangle {
                                            required property var modelData
                                            required property int index
                                            width: parent.width
                                            height: 34
                                            radius: Style.smallRadius
                                            color: index === 0 ? Style.selection : "transparent"

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 10
                                                spacing: 8
                                                Glyph { name: index === 2 ? "images" : "documents"; size: 14; color: theme.accent }
                                                Text { Layout.fillWidth: true; text: modelData.name; font.pixelSize: 11; font.weight: Font.Medium; color: theme.foreground; elide: Text.ElideRight }
                                                Text { text: modelData.meta; font.pixelSize: 9; color: Style.muted }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        // Stage 4: Storage Mosaic & Safe Clean Up.
                        ColumnLayout {
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                spacing: 4

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.preferredWidth: 2
                                    radius: Style.controlRadius
                                    color: Style.categoryColor("videos")
                                    opacity: 0.88
                                    Column {
                                        anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 10
                                        Text { text: qsTr("Videos"); font.pixelSize: 12; font.weight: Font.DemiBold; color: Style.onColor(Style.categoryColor("videos")) }
                                        Text { text: "14.2 GB"; font.pixelSize: 10; color: Style.onColor(Style.categoryColor("videos")); opacity: 0.85 }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    Layout.preferredWidth: 1.4
                                    spacing: 4

                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        Layout.preferredHeight: 1.3
                                        radius: Style.controlRadius
                                        color: Style.categoryColor("images")
                                        opacity: 0.88
                                        Column {
                                            anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 10
                                            Text { text: qsTr("Images"); font.pixelSize: 11; font.weight: Font.DemiBold; color: Style.onColor(Style.categoryColor("images")) }
                                            Text { text: "6.8 GB"; font.pixelSize: 9; color: Style.onColor(Style.categoryColor("images")); opacity: 0.85 }
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 4

                                        Rectangle {
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: Style.controlRadius
                                            color: Style.categoryColor("documents"); opacity: 0.88
                                            Text { anchors.centerIn: parent; text: "PDF"; font.pixelSize: 10; font.weight: Font.DemiBold; color: Style.onColor(Style.categoryColor("documents")) }
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; Layout.fillHeight: true; radius: Style.controlRadius
                                            color: Style.categoryColor("archives"); opacity: 0.88
                                            Text { anchors.centerIn: parent; text: "ZIP"; font.pixelSize: 10; font.weight: Font.DemiBold; color: Style.onColor(Style.categoryColor("archives")) }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: 1
                                border.color: Style.border

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8

                                    Glyph { name: "check_circle"; size: 14; color: Style.categoryColor("documents") }
                                    Text {
                                        Layout.fillWidth: true
                                        text: qsTr("Nothing is ever permanently deleted — everything goes to the trash.")
                                        font.pixelSize: 10
                                        color: Style.secondary
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Footer: warm thank-you & clickable praise email + quick-start actions.
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Column {
                    spacing: 2
                    Text {
                        text: qsTr("Thank you for trying Hylla · Like it? Send praise or ideas:")
                        font.pixelSize: 10
                        color: Style.muted
                    }
                    Text {
                        text: "tomerik@larsendatasupport.no"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: theme.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.copyEmail("tomerik@larsendatasupport.no")
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: homeBtnLabel.implicitWidth + 24
                    radius: Style.controlRadius
                    color: homeBtnMouse.containsMouse ? Style.controlHover : Style.control
                    border.width: 1
                    border.color: Style.border
                    scale: homeBtnMouse.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                    Text {
                        id: homeBtnLabel
                        anchors.centerIn: parent
                        text: qsTr("Open Home folder")
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: theme.foreground
                    }
                    MouseArea {
                        id: homeBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: welcome.openFolder()
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: startBtnLabel.implicitWidth + 28
                    radius: Style.controlRadius
                    color: startBtnMouse.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent
                    scale: startBtnMouse.pressed ? 0.97 : 1
                    Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                    Text {
                        id: startBtnLabel
                        anchors.centerIn: parent
                        text: qsTr("Start looking")
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: theme.accentForeground
                    }
                    MouseArea {
                        id: startBtnMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: welcome.start()
                    }
                }
            }
        }
    }

    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.97; to: 1.0; duration: 240; easing.type: Easing.OutCubic }
    }

    Component.onCompleted: enterAnim.start()
}
