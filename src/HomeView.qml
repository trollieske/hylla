import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// My Computer: the unified landing view combining disk & library storage,
// path jump, mounted volumes, quick network/cloud status, recent files, and
// safe clean-up highlights — without redundant shelf cards already in the sidebar.
Flickable {
    id: home
    clip: true
    contentHeight: column.implicitHeight + 40
    boundsBehavior: Flickable.StopAtBounds
    flickDeceleration: 1500
    maximumFlickVelocity: 2800
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    signal context(var place)
    signal connectServerAsked()
    signal addCloudAsked(string providerKey)
    signal openSettingsAsked(int tabIndex)

    readonly property color muted: Style.secondary
    readonly property int volumeCols: width < 760 ? 1 : (backend.places.length === 3 ? 3 : 2)
    readonly property bool anyNetworkOn: backend.networkEnabled || backend.tailnetEnabled || backend.cloudEnabled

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

    Column {
        id: column
        x: 24
        y: 16
        width: home.width - 48
        spacing: 20

        // --------------------------------------------- top status & quick pills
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

            Rectangle {
                visible: home.showFreed && backend.lastFreedBytes > 0
                Layout.preferredHeight: 22
                Layout.preferredWidth: freedLabel.implicitWidth + 16
                radius: Style.chipRadius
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

            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: srvBtnRow.implicitWidth + 18
                radius: Style.controlRadius
                color: srvBtnHover.containsMouse ? Style.controlHover : Style.control
                border.width: 1
                border.color: Style.border

                Row {
                    id: srvBtnRow
                    anchors.centerIn: parent
                    spacing: 6
                    Glyph { anchors.verticalCenter: parent.verticalCenter; name: "server"; size: 12; color: Style.secondary }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Connect to server…"); font.pixelSize: 11; font.weight: Font.Medium; color: theme.foreground }
                }
                MouseArea {
                    id: srvBtnHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: home.connectServerAsked()
                }
            }

            Rectangle {
                Layout.preferredHeight: 28
                Layout.preferredWidth: cfgBtnRow.implicitWidth + 18
                radius: Style.controlRadius
                color: cfgBtnHover.containsMouse ? Style.controlHover : Style.control
                border.width: 1
                border.color: Style.border

                Row {
                    id: cfgBtnRow
                    anchors.centerIn: parent
                    spacing: 6
                    Glyph { anchors.verticalCenter: parent.verticalCenter; name: "settings"; size: 12; color: Style.secondary }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Settings"); font.pixelSize: 11; font.weight: Font.Medium; color: theme.foreground }
                }
                MouseArea {
                    id: cfgBtnHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: home.openSettingsAsked(0)
                }
            }
        }

        // ----------------------------------------- disk & library storage bar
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
                        text: qsTr("Storage overview")
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Item { Layout.fillWidth: true }
                    Text {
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
                                radius: Math.min(5, Style.smallRadius)
                                color: Style.categoryColor(modelData.key)
                                opacity: barHover.hovered ? 1 : 0.86
                                Behavior on width { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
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

        // ----------------------------------------------------- go to any path
        Rectangle {
            width: parent.width
            height: 42
            radius: Style.radius
            color: Style.panel
            border.width: 1
            border.color: homePathField.activeFocus ? theme.accent : Style.border
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Glyph {
                id: pathGlyph
                name: "folder"
                size: 15
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                color: Style.secondary
            }

            TextField {
                id: homePathField
                objectName: "pathField"
                anchors.left: pathGlyph.right
                anchors.leftMargin: 10
                anchors.right: goButton.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                color: theme.foreground
                font.pixelSize: 12
                background: Item {}
                padding: 0
                selectByMouse: true
                onAccepted: {
                    backend.goToPath(text);
                    text = "";
                }
            }

            Text {
                anchors.left: pathGlyph.right
                anchors.leftMargin: 10
                anchors.right: goButton.left
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Go to a folder: /, ~/Documents, /run/media/…")
                font.pixelSize: 12
                color: Style.muted
                elide: Text.ElideRight
                visible: homePathField.text === "" && !homePathField.activeFocus
            }

            Rectangle {
                id: goButton
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                width: goLabel.implicitWidth + 24
                height: 28
                radius: Style.controlRadius
                color: goHover.containsMouse ? Style.controlHover : Style.control
                border.width: 1
                border.color: Style.border

                Text {
                    id: goLabel
                    anchors.centerIn: parent
                    text: qsTr("Go")
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: theme.foreground
                }
                MouseArea {
                    id: goHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        backend.goToPath(homePathField.text);
                        homePathField.text = "";
                    }
                }
            }
        }

        // ------------------------------------------------------------ volumes
        Column {
            width: parent.width
            spacing: 10

            Text {
                text: qsTr("Volumes")
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: theme.foreground
            }

            Grid {
                id: placesGrid
                width: parent.width
                columns: home.volumeCols
                spacing: 12

                readonly property int cardWidth: Math.floor((width - (columns - 1) * spacing) / columns)

                Repeater {
                    model: backend.places

                    delegate: Item {
                        id: place
                        required property var modelData
                        readonly property string dropPath: modelData.path
                        readonly property bool isMounted: place.modelData.mounted !== false
                        readonly property bool isEjectable: place.modelData.ejectable === true
                        readonly property string driveType: place.modelData.driveType || "nvme"
                        readonly property string driveBadge: place.modelData.driveBadge || "SSD"
                        readonly property color driveTint: place.modelData.kind === "home" ? theme.accent
                            : place.modelData.kind === "external" ? Style.categoryColor("documents")
                            : Style.categoryColor("images")
                        readonly property color pinGold: theme.light ? "#C7962B" : "#E5B94C"
                        readonly property real usedRatio: Math.max(0, Math.min(1, place.modelData.usedShare || 0))

                        width: placesGrid.cardWidth
                        height: 112
                        opacity: place.isMounted || placePointer.containsMouse ? 1.0 : 0.78
                        scale: placePointer.containsMouse ? 1.012 : 1
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on opacity { NumberAnimation { duration: 130 } }

                        // === LEFT HARDWARE CONNECTOR (adapts to real drive type) ===
                        Item {
                            id: connector
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: place.driveType === "nvme" || place.driveType === "usb" ? 17
                                 : place.driveType === "sata" ? 10 : 0
                            height: parent.height - 26
                            visible: width > 0

                            // M.2 NVMe M-key gold pins
                            Item {
                                anchors.fill: parent
                                visible: place.driveType === "nvme"

                                Rectangle {
                                    anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                    height: Math.round(parent.height * 0.62); radius: 4
                                    color: theme.light ? "#2B2F38" : "#16181E"
                                    border.width: 1; border.color: Style.border
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 3; spacing: 4
                                        Repeater {
                                            model: 6
                                            Rectangle { width: 11; height: 3; radius: 1; color: place.pinGold; opacity: placePointer.containsMouse ? 1.0 : 0.85 }
                                        }
                                    }
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
                                    height: Math.round(parent.height * 0.24); radius: 4
                                    color: theme.light ? "#2B2F38" : "#16181E"
                                    border.width: 1; border.color: Style.border
                                    Column {
                                        anchors.verticalCenter: parent.verticalCenter; anchors.left: parent.left; anchors.leftMargin: 3; spacing: 4
                                        Repeater {
                                            model: 2
                                            Rectangle { width: 11; height: 3; radius: 1; color: place.pinGold; opacity: placePointer.containsMouse ? 1.0 : 0.85 }
                                        }
                                    }
                                }
                            }

                            // USB anodized metallic plug
                            Rectangle {
                                visible: place.driveType === "usb"
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left; anchors.right: parent.right
                                height: 36; radius: 4
                                color: theme.light ? "#B4BAC6" : "#444954"
                                border.width: 1; border.color: Style.border
                                Column {
                                    anchors.centerIn: parent; spacing: 6
                                    Rectangle { width: 7; height: 4; radius: 1; color: theme.background; opacity: 0.7 }
                                    Rectangle { width: 7; height: 4; radius: 1; color: theme.background; opacity: 0.7 }
                                }
                            }

                            // 2.5" SATA L-key connector edge
                            Rectangle {
                                visible: place.driveType === "sata"
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left; anchors.right: parent.right
                                height: 54; radius: 2
                                color: theme.light ? "#2B2F38" : "#16181E"
                                border.width: 1; border.color: Style.border
                                Rectangle {
                                    anchors.top: parent.top; anchors.topMargin: 5
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 3; height: 26; radius: 1; color: place.pinGold; opacity: 0.8
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    width: 3; height: 12; radius: 1; color: place.pinGold; opacity: 0.8
                                }
                            }
                        }

                        // === MAIN HARDWARE CHASSIS BODY ===
                        Rectangle {
                            id: ssdBody
                            anchors.left: connector.right
                            anchors.leftMargin: connector.width > 0 ? -3 : 0
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            radius: Style.radius
                            color: Style.panel
                            border.width: 1
                            border.color: placePointer.containsMouse ? place.driveTint : Style.border
                            clip: true
                            Behavior on border.color { ColorAnimation { duration: 140 } }

                            // Subtle top metallic sheen + etched groove
                            Rectangle {
                                anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
                                height: 1; color: Style.topHighlight
                            }
                            Rectangle {
                                anchors.top: parent.top; anchors.topMargin: 6
                                anchors.left: parent.left; anchors.leftMargin: 18
                                anchors.right: parent.right; anchors.rightMargin: 28
                                height: 1; color: Style.hairline; opacity: 0.7
                            }

                            // HDD precision spinning-platter rings etched subtly on right side
                            Item {
                                visible: place.driveType === "hdd"
                                anchors.right: parent.right; anchors.rightMargin: 16
                                anchors.verticalCenter: parent.verticalCenter
                                width: 64; height: 64
                                opacity: 0.14
                                Rectangle { anchors.centerIn: parent; width: 62; height: 62; radius: 31; color: "transparent"; border.width: 1.5; border.color: theme.foreground }
                                Rectangle { anchors.centerIn: parent; width: 42; height: 42; radius: 21; color: "transparent"; border.width: 1; border.color: theme.foreground }
                                Rectangle { anchors.centerIn: parent; width: 16; height: 16; radius: 8; color: theme.foreground }
                            }

                            // SD card gold contact bar on left edge
                            Column {
                                visible: place.driveType === "sd"
                                anchors.left: parent.left; anchors.leftMargin: 5
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 4
                                Repeater {
                                    model: 7
                                    Rectangle { width: 4; height: 7; radius: 1; color: place.pinGold; opacity: 0.8 }
                                }
                            }

                            // Left subtle accent stripe
                            Rectangle {
                                visible: place.driveType !== "sd"
                                anchors.left: parent.left; anchors.leftMargin: 5
                                anchors.top: parent.top; anchors.topMargin: 14
                                anchors.bottom: parent.bottom; anchors.bottomMargin: 14
                                width: 2; radius: 1
                                color: place.driveTint
                                opacity: placePointer.containsMouse ? 0.9 : 0.45
                                Behavior on opacity { NumberAnimation { duration: 140 } }
                            }

                            // Drive identity + hardware spec header
                            RowLayout {
                                anchors.left: parent.left; anchors.leftMargin: 16
                                anchors.right: parent.right; anchors.rightMargin: place.driveType === "nvme" ? 26 : 16
                                anchors.top: parent.top; anchors.topMargin: 14
                                spacing: 10

                                Rectangle {
                                    Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 9
                                    color: Qt.rgba(place.driveTint.r, place.driveTint.g, place.driveTint.b, 0.16)
                                    border.width: 1
                                    border.color: Qt.rgba(place.driveTint.r, place.driveTint.g, place.driveTint.b, 0.30)

                                    Glyph {
                                        anchors.centerIn: parent
                                        name: place.modelData.kind === "home" ? "home" : place.modelData.kind === "external" ? "download" : "disk"
                                        size: 16
                                        color: place.driveTint
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 7

                                        Text {
                                            text: place.modelData.name
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                            color: theme.foreground
                                            elide: Text.ElideRight
                                        }

                                        Rectangle {
                                            Layout.preferredHeight: 16
                                            Layout.preferredWidth: specTag.implicitWidth + 10
                                            radius: 4
                                            color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.07)
                                            border.width: 1
                                            border.color: Style.hairline

                                            Text {
                                                id: specTag
                                                anchors.centerIn: parent
                                                text: place.driveBadge
                                                font.pixelSize: 8
                                                font.family: "monospace"
                                                font.weight: Font.DemiBold
                                                font.letterSpacing: 0.5
                                                color: Style.secondary
                                            }
                                        }
                                        Item { Layout.fillWidth: true }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: place.isMounted ? place.modelData.path : (place.modelData.device + " · " + qsTr("Not mounted"))
                                        font.pixelSize: 10
                                        font.family: "monospace"
                                        color: Style.muted
                                        elide: Text.ElideMiddle
                                    }
                                }

                                Row {
                                    spacing: 6
                                    Layout.alignment: Qt.AlignVCenter

                                    // 1-click Mount pill for unmounted USB / SD drives
                                    Rectangle {
                                        visible: !place.isMounted
                                        width: mntBtnTxt.implicitWidth + 16
                                        height: 24
                                        radius: Style.smallRadius
                                        color: mntHover.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent
                                        z: 8
                                        Text { id: mntBtnTxt; anchors.centerIn: parent; text: qsTr("Mount"); font.pixelSize: 10; font.weight: Font.DemiBold; color: theme.accentForeground }
                                        MouseArea { id: mntHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.mountDevice(place.modelData.device) }
                                    }

                                    // 1-click Safe Eject button for mounted USB / SD drives
                                    Rectangle {
                                        visible: place.isMounted && place.isEjectable && place.modelData.device !== ""
                                        width: 24; height: 24; radius: 12
                                        color: uejH.containsMouse ? Style.controlHover : Style.control
                                        border.width: 1; border.color: Style.border
                                        z: 8
                                        Glyph { anchors.centerIn: parent; name: "eject"; size: 11; color: Style.secondary }
                                        ToolTip.visible: uejH.containsMouse
                                        ToolTip.text: qsTr("Eject")
                                        ToolTip.delay: 350
                                        MouseArea { id: uejH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: backend.ejectDevice(place.modelData.device) }
                                    }

                                    Rectangle {
                                        visible: place.isMounted
                                        width: 7; height: 7; radius: 3.5
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: place.driveTint
                                        opacity: placePointer.containsMouse ? 1 : 0.78
                                    }
                                    Text {
                                        visible: place.isMounted
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: Math.round(place.usedRatio * 100) + "%"
                                        font.pixelSize: 12
                                        font.family: "monospace"
                                        font.weight: Font.DemiBold
                                        color: theme.foreground
                                    }
                                }
                            }

                            // === CAPACITY BAR (segmented NAND cells for SSD/NVMe/USB/SD, smooth bar for HDD) ===
                            ColumnLayout {
                                anchors.left: parent.left; anchors.leftMargin: 16
                                anchors.right: parent.right; anchors.rightMargin: place.driveType === "nvme" ? 26 : 16
                                anchors.bottom: parent.bottom; anchors.bottomMargin: 13
                                spacing: 6

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: place.driveType === "hdd" ? 8 : 14
                                    spacing: place.driveType === "hdd" ? 0 : 3

                                    Repeater {
                                        model: place.driveType === "hdd" ? 1 : 16

                                        delegate: Rectangle {
                                            required property int index
                                            readonly property real cellPos: (index + 0.5) / 16.0
                                            readonly property bool filled: place.driveType !== "hdd" && (cellPos <= place.usedRatio || (index === 0 && place.usedRatio > 0.005))
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            radius: place.driveType === "hdd" ? 4 : 3
                                            color: filled ? place.driveTint
                                                 : Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, theme.light ? 0.08 : 0.07)
                                            opacity: filled ? (placePointer.containsMouse ? 0.96 : 0.84) : 1

                                            Rectangle {
                                                visible: place.driveType === "hdd"
                                                anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                                width: Math.max(4, parent.width * place.usedRatio)
                                                radius: 4
                                                color: place.driveTint
                                                opacity: 0.88
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: place.isMounted
                                              ? qsTr("%1 free of %2").arg(place.modelData.freeText).arg(place.modelData.sizeText)
                                              : qsTr("%1 · Click to mount").arg(place.modelData.sizeText)
                                        font.pixelSize: 10
                                        color: home.muted
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: place.modelData.driveModel ? place.modelData.driveModel : place.modelData.sizeText
                                        font.pixelSize: 9
                                        font.family: "monospace"
                                        font.weight: Font.Medium
                                        color: Style.muted
                                        elide: Text.ElideRight
                                        Layout.maximumWidth: 160
                                    }
                                }
                            }

                            // Right-edge M.2 semicircular mounting screw notch (ONLY on M.2 NVMe!)
                            Rectangle {
                                visible: place.driveType === "nvme"
                                width: 18; height: 18; radius: 9
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right; anchors.rightMargin: -9
                                color: theme.background
                                border.width: 1
                                border.color: placePointer.containsMouse ? place.driveTint : Style.border
                                Behavior on border.color { ColorAnimation { duration: 140 } }

                                Rectangle {
                                    width: 7; height: 7; radius: 3.5
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.left: parent.left; anchors.leftMargin: 3
                                    color: Style.muted; opacity: 0.55
                                }
                            }
                        }

                        DropArea {
                            id: placeDrop
                            anchors.fill: parent
                            onEntered: drag => {
                                drag.accept(Qt.MoveAction);
                                win.dropTargetPath = place.modelData.path;
                            }
                            onExited: if (win.dropTargetPath === place.modelData.path)
                                win.dropTargetPath = "";
                            onDropped: drop => {
                                const sources = backend.dropSources(drop.urls);
                                if (sources.length > 0)
                                    backend.movePaths(sources, place.modelData.path);
                            }
                        }

                        Rectangle {
                            anchors.fill: ssdBody
                            anchors.margins: 1
                            radius: ssdBody.radius
                            color: Style.dropFill
                            border.width: 2
                            border.color: theme.accent
                            visible: win.dropTargetPath === place.modelData.path || placeDrop.containsDrag
                            z: 5
                        }

                        MouseArea {
                            id: placePointer
                            anchors.fill: parent
                            anchors.rightMargin: place.isEjectable ? 56 : 0
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (!place.isMounted) {
                                    backend.mountDevice(place.modelData.device);
                                    return;
                                }
                                if (mouse.button === Qt.RightButton)
                                    home.context(place.modelData);
                                else
                                    backend.navigate(place.modelData.path);
                            }
                        }
                    }
                }
            }
        }

        // ------------------------------------- cloud & network mounted volumes
        Column {
            width: parent.width
            spacing: 10
            visible: backend.remotePlaces.length > 0

            Text {
                text: qsTr("Cloud & network volumes")
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: theme.foreground
            }

            Grid {
                id: remoteGrid
                width: parent.width
                columns: home.width < 760 ? 1 : (backend.remotePlaces.length === 1 ? 1 : 2)
                spacing: 12

                readonly property int cardWidth: Math.floor((width - (columns - 1) * spacing) / columns)

                Repeater {
                    model: backend.remotePlaces

                    delegate: Rectangle {
                        id: rPlace
                        required property var modelData
                        readonly property string dropPath: modelData.path
                        readonly property bool isCloud: modelData.driveType === "cloud"
                        readonly property color tint: isCloud ? Style.categoryColor("music") : Style.categoryColor("images")
                        readonly property real usedRatio: Math.max(0, Math.min(1, modelData.usedShare || 0))

                        width: remoteGrid.cardWidth
                        height: 98
                        radius: Style.radius + 4
                        color: Style.panel
                        border.width: 1
                        border.color: rPointer.containsMouse ? rPlace.tint : Style.border
                        scale: rPointer.containsMouse ? 1.008 : 1
                        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }
                        clip: true

                        // Soft atmospheric cloud aura on the left edge (distinguishes
                        // cloud/network mounts unmistakably from physical hardware disks).
                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: 110
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: Qt.rgba(rPlace.tint.r, rPlace.tint.g, rPlace.tint.b, theme.light ? 0.14 : 0.16) }
                                GradientStop { position: 1.0; color: "transparent" }
                            }
                        }

                        // Sculpted Cloud / Server emblem on the left
                        Item {
                            id: cloudEmblem
                            anchors.left: parent.left
                            anchors.leftMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: 52
                            height: 52

                            // Layered translucent cloud halo
                            Rectangle {
                                anchors.centerIn: parent
                                width: 52; height: 52; radius: 26
                                color: Qt.rgba(rPlace.tint.r, rPlace.tint.g, rPlace.tint.b, 0.15)
                                border.width: 1
                                border.color: Qt.rgba(rPlace.tint.r, rPlace.tint.g, rPlace.tint.b, 0.30)
                            }
                            Glyph {
                                anchors.centerIn: parent
                                name: rPlace.isCloud ? "cloud" : "server"
                                size: 24
                                color: rPlace.tint
                            }
                            // Live online sync indicator dot
                            Rectangle {
                                width: 10; height: 10; radius: 5
                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.margins: 2
                                color: theme.colors.green || theme.accent
                                border.width: 2; border.color: Style.panel
                            }
                        }

                        ColumnLayout {
                            anchors.left: cloudEmblem.right
                            anchors.leftMargin: 14
                            anchors.right: parent.right
                            anchors.rightMargin: 16
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 7

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: rPlace.modelData.name
                                    font.pixelSize: 14
                                    font.weight: Font.DemiBold
                                    color: theme.foreground
                                    elide: Text.ElideRight
                                }

                                Rectangle {
                                    Layout.preferredHeight: 18
                                    Layout.preferredWidth: rBadgeTxt.implicitWidth + 12
                                    radius: Style.chipRadius
                                    color: Qt.rgba(rPlace.tint.r, rPlace.tint.g, rPlace.tint.b, 0.18)

                                    Text {
                                        id: rBadgeTxt
                                        anchors.centerIn: parent
                                        text: rPlace.isCloud ? qsTr("Cloud") : qsTr("Network")
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        color: rPlace.tint
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // 1-click Disconnect / Eject button
                                Rectangle {
                                    Layout.preferredWidth: 26; Layout.preferredHeight: 26; radius: 13
                                    color: ejH.containsMouse ? Style.controlHover : Style.control
                                    border.width: 1; border.color: Style.border
                                    z: 8
                                    Glyph { anchors.centerIn: parent; name: "eject"; size: 12; color: Style.secondary }
                                    ToolTip.visible: ejH.containsMouse
                                    ToolTip.text: qsTr("Disconnect")
                                    ToolTip.delay: 350
                                    MouseArea {
                                        id: ejH
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (rPlace.isCloud)
                                                backend.unmountCloudService(rPlace.modelData.name);
                                            else
                                                backend.unmountLocation(rPlace.modelData.path);
                                        }
                                    }
                                }
                            }

                            // Smooth quota bar
                            Item {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 6

                                Rectangle { anchors.fill: parent; radius: 3; color: Style.hairline }
                                Rectangle {
                                    anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                                    width: Math.max(4, parent.width * rPlace.usedRatio)
                                    radius: 3
                                    color: rPlace.tint
                                    opacity: 0.9
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: rPlace.modelData.total > 0
                                          ? qsTr("%1 free of %2").arg(rPlace.modelData.freeText).arg(rPlace.modelData.sizeText)
                                          : qsTr("Connected")
                                    font.pixelSize: 10
                                    color: home.muted
                                }
                                Item { Layout.fillWidth: true }
                                Text {
                                    visible: rPlace.modelData.total > 0
                                    text: Math.round(rPlace.usedRatio * 100) + "%"
                                    font.pixelSize: 10
                                    font.family: "monospace"
                                    font.weight: Font.DemiBold
                                    color: Style.secondary
                                }
                            }
                        }

                        DropArea {
                            id: rDrop
                            anchors.fill: parent
                            onEntered: drag => {
                                drag.accept(Qt.MoveAction);
                                win.dropTargetPath = rPlace.modelData.path;
                            }
                            onExited: if (win.dropTargetPath === rPlace.modelData.path)
                                win.dropTargetPath = "";
                            onDropped: drop => {
                                const sources = backend.dropSources(drop.urls);
                                if (sources.length > 0)
                                    backend.movePaths(sources, rPlace.modelData.path);
                            }
                        }

                        Rectangle {
                            anchors.fill: parent; anchors.margins: 1; radius: rPlace.radius
                            color: Style.dropFill; border.width: 2; border.color: theme.accent
                            visible: win.dropTargetPath === rPlace.modelData.path || rDrop.containsDrag
                            z: 5
                        }

                        MouseArea {
                            id: rPointer
                            anchors.fill: parent
                            anchors.rightMargin: 44
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    home.context(rPlace.modelData);
                                else
                                    backend.navigate(rPlace.modelData.path);
                            }
                        }
                    }
                }
            }
        }

        // --------------------------------------- cloud, tailnet & network card
        Rectangle {
            width: parent.width
            height: netStripCol.implicitHeight + 28
            radius: Style.radius
            color: Style.panel
            border.width: 1
            border.color: Style.border

            ColumnLayout {
                id: netStripCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 14
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Glyph {
                        name: "cloud"
                        size: 16
                        color: home.anyNetworkOn ? theme.accent : Style.secondary
                    }
                    Text {
                        Layout.fillWidth: true
                        text: home.anyNetworkOn
                              ? (backend.networkBusy ? qsTr("Checking network & cloud…")
                                 : qsTr("%1 shares · %2 Tailnet peers · %3 cloud")
                                     .arg(backend.networkLocations.length)
                                     .arg(backend.tailnetPeers.length)
                                     .arg(backend.cloudServices.length))
                              : qsTr("Network, Tailnet & Cloud — optional, enable only what you use")
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: theme.foreground
                        elide: Text.ElideRight
                    }
                    Text {
                        text: qsTr("Add cloud…")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: theme.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -8
                            cursorShape: Qt.PointingHandCursor
                            onClicked: home.addCloudAsked("drive")
                        }
                    }
                    Text {
                        text: "·"
                        font.pixelSize: 11
                        color: Style.muted
                    }
                    Text {
                        text: qsTr("Configure →")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Style.secondary
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -8
                            cursorShape: Qt.PointingHandCursor
                            onClicked: home.openSettingsAsked(1)
                        }
                    }
                }

                // Clear, calm badges — click any cloud provider to sign in directly!
                Flow {
                    Layout.fillWidth: true
                    spacing: 6

                    Repeater {
                        model: [
                            { label: "Google Drive", action: "cloud", key: "drive" },
                            { label: "OneDrive",     action: "cloud", key: "onedrive" },
                            { label: "Dropbox",      action: "cloud", key: "dropbox" },
                            { label: "Nextcloud",    action: "cloud", key: "webdav" },
                            { label: "Proton Drive", action: "cloud", key: "protondrive" },
                            { label: "pCloud",       action: "cloud", key: "pcloud" },
                            { label: "Box",          action: "cloud", key: "box" },
                            { label: "Mega",         action: "cloud", key: "mega" },
                            { label: "iCloud",       action: "settings", key: "" },
                            { label: "Tailscale",    action: "settings", key: "" },
                            { label: "SMB / SFTP",   action: "server", key: "" }
                        ]

                        delegate: Rectangle {
                            required property var modelData
                            height: 22
                            width: provTxt.implicitWidth + 14
                            radius: Style.chipRadius
                            color: provHover.containsMouse ? Style.accentSoft : (home.anyNetworkOn ? Style.accentSoft : Style.control)
                            border.width: 1
                            border.color: provHover.containsMouse || home.anyNetworkOn ? Style.accentHairline : Style.hairline

                            Text {
                                id: provTxt
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: provHover.containsMouse || home.anyNetworkOn ? theme.foreground : Style.secondary
                            }
                            MouseArea {
                                id: provHover
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.action === "cloud")
                                        home.addCloudAsked(modelData.key);
                                    else if (modelData.action === "server")
                                        home.connectServerAsked();
                                    else
                                        home.openSettingsAsked(1);
                                }
                            }
                        }
                    }
                }
            }
        }

        // ----------------------------------------------------- recently added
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
                        Behavior on border.color { ColorAnimation { duration: 150 } }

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

        // -------------------------------------------------------- worth a look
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
                columns: home.volumeCols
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
                        Behavior on border.color { ColorAnimation { duration: 140 } }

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

        Item { width: 1; height: 8 }
    }
}
