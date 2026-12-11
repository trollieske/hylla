import QtQuick
import QtQuick.Layouts

import "style"

// Interactive welcome showcase: shows what Hylla does visually across four
// clickable pillars, adapts live to Omarchy's active theme, and uses only
// one-shot transitions (zero idle animations or GPU overhead).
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
            summary: qsTr("Navigate folders in Finder-style columns, open tabs with Ctrl+T, or drag files across a split pane.")
        },
        {
            icon: "search",
            color: Style.categoryColor("images"),
            title: qsTr("Search in plain words"),
            summary: qsTr("Ask for “pdfs from last week over 2 mb” or search words inside PDFs, Office docs and screenshots.")
        },
        {
            icon: "storage",
            color: Style.categoryColor("documents"),
            title: qsTr("Storage map & safe clean up"),
            summary: qsTr("Spot huge files instantly on a disk mosaic, find copies, and tidy up — always via the trash.")
        },
        {
            icon: "check_circle",
            color: Style.categoryColor("videos"),
            title: qsTr("Private & built for Omarchy"),
            summary: qsTr("100% local with no accounts or uploads. Follows your Omarchy theme, rounding and language live.")
        }
    ]

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(820, welcome.width - 56)
        height: Math.min(welcome.height - 56, 560)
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
            anchors.margins: 28
            spacing: 20

            // Hero header.
            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                Rectangle {
                    Layout.preferredWidth: 54
                    Layout.preferredHeight: 54
                    radius: 15
                    color: Style.accentSoft
                    border.width: 1
                    border.color: Style.accentHairline

                    Image {
                        anchors.centerIn: parent
                        width: 34
                        height: 34
                        source: "qrc:/hylla.svg"
                        sourceSize.width: 72
                        sourceSize.height: 72
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        text: qsTr("Welcome to Hylla")
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Text {
                        Layout.fillWidth: true
                        text: qsTr("Your files, on shelves you can see — fast, local, and effortless to organize.")
                        font.pixelSize: 12
                        color: Style.secondary
                        elide: Text.ElideRight
                    }
                }
            }

            // Interactive showcase: 4 feature pillars on the left, live visual
            // mini-stage on the right.
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 18

                ColumnLayout {
                    Layout.minimumWidth: 270
                    Layout.preferredWidth: 315
                    Layout.maximumWidth: 330
                    Layout.fillHeight: true
                    spacing: 8

                    Repeater {
                        model: welcome.features

                        delegate: Rectangle {
                            id: pill
                            required property var modelData
                            required property int index

                            readonly property bool selected: welcome.activeFeature === pill.index

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: Style.radius
                            color: pill.selected ? Style.selection
                                 : pillMouse.containsMouse ? Style.hover : Style.panel
                            border.width: 1
                            border.color: pill.selected ? Style.accentHairline : Style.border
                            Behavior on color { ColorAnimation { duration: 120 } }
                            Behavior on border.color { ColorAnimation { duration: 120 } }

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 12
                                spacing: 11

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 9
                                    color: Qt.rgba(pill.modelData.color.r, pill.modelData.color.g, pill.modelData.color.b, 0.18)

                                    Glyph {
                                        anchors.centerIn: parent
                                        name: pill.modelData.icon
                                        size: 16
                                        color: pill.modelData.color
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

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
                            duration: 160
                            easing.type: Easing.OutCubic
                        }

                        // Stage 0: Columns + Split View visual preview.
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

                                    // Mini Column 1
                                    Column {
                                        Layout.preferredWidth: 120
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

                                    // Mini Column 2 (active accent pill)
                                    Column {
                                        Layout.preferredWidth: 120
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

                                    // Mini Preview pane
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
                                        "Ctrl+L  " + qsTr("Type a path")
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

                        // Stage 1: Plain-English & OCR Search visual preview.
                        ColumnLayout {
                            spacing: 12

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

                        // Stage 2: Storage Mosaic & Safe Clean Up visual preview.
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

                        // Stage 3: Privacy & Omarchy live theme preview.
                        ColumnLayout {
                            spacing: 12

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 72
                                radius: Style.controlRadius
                                color: theme.background
                                border.width: 1
                                border.color: Style.border

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    spacing: 8

                                    Text {
                                        text: qsTr("Live Omarchy palette")
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        color: theme.foreground
                                    }
                                    Row {
                                        spacing: 8
                                        Repeater {
                                            model: [theme.accent, Style.categoryColor("images"), Style.categoryColor("videos"),
                                                    Style.categoryColor("music"), Style.categoryColor("documents"),
                                                    Style.categoryColor("archives"), Style.categoryColor("apps")]
                                            delegate: Rectangle {
                                                required property color modelData
                                                width: 24; height: 24; radius: 12
                                                color: modelData
                                                border.width: 1
                                                border.color: Style.border
                                            }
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
                                    spacing: 8

                                    Repeater {
                                        model: [
                                            { k: "Space", v: qsTr("Quick look at the file") },
                                            { k: "/", v: qsTr("Search, as you would say it") },
                                            { k: "Ctrl+Z", v: qsTr("Undo the last thing done to a file") },
                                            { k: "Alt+Drag", v: qsTr("Drag files out to other apps") }
                                        ]
                                        delegate: RowLayout {
                                            required property var modelData
                                            Layout.fillWidth: true
                                            spacing: 10

                                            Rectangle {
                                                Layout.preferredWidth: 68
                                                Layout.preferredHeight: 22
                                                radius: 5
                                                color: Style.control
                                                border.width: 1
                                                border.color: Style.border
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: modelData.k
                                                    font.pixelSize: 10
                                                    font.weight: Font.DemiBold
                                                    color: theme.accent
                                                }
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.v
                                                font.pixelSize: 11
                                                color: Style.secondary
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }
                                    Item { Layout.fillHeight: true }
                                }
                            }
                        }
                    }
                }
            }

            // Clean footer bar with keyboard hint and quick-start buttons.
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    text: qsTr("Press ? for every shortcut")
                    font.pixelSize: 11
                    color: Style.muted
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

    // Crisp one-shot entrance choreography (stops completely after 260 ms = 0% idle GPU).
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.97; to: 1.0; duration: 260; easing.type: Easing.OutCubic }
    }

    Component.onCompleted: enterAnim.start()
}
