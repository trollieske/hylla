import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// Tidy Finder & Windows Quick-Access inspired source list:
// Home/Recents/Computer at the top, Favorites immediately reachable for fast
// drops and quick jumps, collapsible Shelves and Tools sections, and a live
// disk meter at the foot.
Rectangle {
    id: sidebar

    property string current: backend.section
    signal chosen(string section)
    signal openInTab(string path)
    signal openInSplit(string path)
    signal connectServerAsked()
    signal openSettingsAsked(int tabIndex)
    signal workspaceChosen(var workspace)

    property bool shelvesExpanded: true
    property bool toolsExpanded: true
    property bool favoritesExpanded: true
    property bool networkExpanded: true

    readonly property bool hasNetworkSection: backend.networkEnabled || backend.tailnetEnabled || backend.cloudEnabled

    color: Style.sunken
    implicitWidth: 236

    readonly property int rowHeight: 29

    component NavRow: Item {
        id: row
        required property string sectionKey
        required property string label
        required property string icon
        property string trailing: ""
        property bool shown: true
        property color iconTint: "transparent"
        property string dropPath: ""
        property bool dangerDrop: false

        width: sidebar.width
        height: shown ? sidebar.rowHeight : 0
        visible: shown

        readonly property bool active: sidebar.current === sectionKey
            || (sectionKey === "home" && sidebar.current === "computer")
            || (sectionKey === "downloads" && backend.section === "folder" && backend.folder === backend.downloadsPath)
        readonly property bool isDropTarget: row.dropPath !== "" && (win.dropTargetPath === row.dropPath || navDrop.containsDrag)

        Item {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10

            Rectangle {
                anchors.fill: parent
                radius: Style.controlRadius
                color: row.isDropTarget ? (row.dangerDrop ? Style.dangerSoft : Style.dropFill)
                     : row.active ? Style.selection
                     : hover.hovered ? Style.hover : "transparent"
                border.width: row.isDropTarget ? 1.5 : 0
                border.color: row.dangerDrop ? Style.danger : theme.accent
                Behavior on color { ColorAnimation { duration: 110 } }
            }

            Rectangle {
                width: 3
                height: parent.height - 13
                radius: 1.5
                anchors.left: parent.left
                anchors.leftMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                color: theme.accent
                opacity: row.active && !row.isDropTarget ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 130 } }
            }

            Glyph {
                id: glyph
                name: row.icon
                size: 15
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 11
                color: row.isDropTarget ? (row.dangerDrop ? Style.danger : theme.accent)
                     : row.active ? theme.accent
                     : row.iconTint !== Qt.rgba(0, 0, 0, 0) ? row.iconTint : Style.secondary
                opacity: row.active || row.isDropTarget ? 1 : 0.88
                Behavior on opacity { NumberAnimation { duration: 110 } }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: glyph.right
                anchors.leftMargin: 10
                anchors.right: count.left
                anchors.rightMargin: 8
                text: row.label
                elide: Text.ElideRight
                font.pixelSize: 12
                font.weight: row.active || row.isDropTarget ? Font.DemiBold : Font.Medium
                color: row.active || row.isDropTarget ? theme.foreground : Style.secondary
                Behavior on color { ColorAnimation { duration: 110 } }
            }

            Text {
                id: count
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: parent.right
                anchors.rightMargin: 10
                text: row.trailing
                font.pixelSize: 11
                font.weight: Font.Medium
                color: row.active ? Style.secondary : Style.muted
                visible: text !== "" && backend.showSidebarCounts
            }
        }

        DropArea {
            id: navDrop
            anchors.fill: parent
            enabled: row.dropPath !== ""
            onEntered: drag => {
                drag.accept(Qt.MoveAction);
                win.dropTargetPath = row.dropPath;
            }
            onExited: if (win.dropTargetPath === row.dropPath)
                win.dropTargetPath = "";
            onDropped: drop => {
                const sources = backend.dropSources(drop.urls);
                if (sources.length === 0)
                    return;
                if (row.dropPath === ":trash")
                    backend.trashPaths(sources);
                else if (row.dropPath.indexOf("/") === 0)
                    backend.movePaths(sources, row.dropPath);
            }
        }

        HoverHandler { id: hover }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (row.sectionKey === "downloads" && backend.downloadsPath !== "")
                    backend.navigate(backend.downloadsPath);
                else
                    sidebar.chosen(row.sectionKey);
            }
        }
    }

    component SectionHeading: Item {
        id: secHead
        required property string label
        property bool shown: true
        property bool collapsible: true
        property bool expanded: true
        signal toggled()

        width: sidebar.width
        height: shown ? 28 : 0
        visible: shown

        Item {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                text: secHead.label
                font.pixelSize: 10
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
                color: headHover.hovered && secHead.collapsible ? Style.secondary : Style.muted
                Behavior on color { ColorAnimation { duration: 100 } }
            }

            Text {
                visible: secHead.collapsible
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                text: "›"
                font.pixelSize: 12
                color: Style.muted
                opacity: headHover.hovered || !secHead.expanded ? 0.85 : 0.35
                rotation: secHead.expanded ? 90 : 0
                Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 110 } }
            }

            HoverHandler { id: headHover }
            MouseArea {
                anchors.fill: parent
                enabled: secHead.collapsible
                cursorShape: secHead.collapsible ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: secHead.toggled()
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Aligned 56px header matching the main toolbar.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 56

            RowLayout {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Image {
                    source: "qrc:/hylla.svg"
                    sourceSize.width: 48
                    sourceSize.height: 48
                    Layout.preferredWidth: 23
                    Layout.preferredHeight: 23
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                }
                Row {
                    spacing: 4
                    Layout.alignment: Qt.AlignVCenter

                    Text {
                        text: "HYLLA"
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        font.letterSpacing: 2.6
                        color: theme.foreground
                    }
                    Rectangle {
                        width: 4
                        height: 4
                        radius: 2
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3
                        color: backend.hollywoodMode ? (theme.light ? "#0066FF" : "#00FF88") : theme.accent
                    }
                }
            }

            // Quick Settings button anchored cleanly in the sidebar header.
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 28
                height: 28
                radius: Style.smallRadius
                color: gearHover.hovered ? Style.hover : "transparent"

                Glyph {
                    anchors.centerIn: parent
                    name: "settings"
                    size: 15
                    color: gearHover.hovered ? theme.foreground : Style.muted
                }
                ToolTip.visible: gearHover.hovered
                ToolTip.text: qsTr("Settings") + " (Ctrl+,)"
                ToolTip.delay: 450
                HoverHandler { id: gearHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sidebar.openSettingsAsked(0)
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            Column {
                id: column
                width: sidebar.width
                spacing: 1

                NavRow {
                    sectionKey: "home"
                    label: qsTr("My Computer")
                    icon: "disk"
                }
                NavRow {
                    sectionKey: "recents"
                    label: qsTr("Recents")
                    icon: "clock"
                }
                NavRow {
                    sectionKey: "downloads"
                    label: qsTr("Downloads")
                    icon: "download"
                    dropPath: backend.downloadsPath
                }

                // FAVORITES right near the top (macOS Finder / Windows Quick Access).
                Item {
                    id: favoritesHeading
                    width: sidebar.width
                    height: 28
                    readonly property string dropPath: ":favorites"
                    readonly property bool isDropTarget: win.dropTargetPath === ":favorites" || favoritesHeaderDrop.containsDrag

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        anchors.topMargin: 2
                        anchors.bottomMargin: 2
                        radius: Style.smallRadius
                        color: favoritesHeading.isDropTarget ? Style.dropFill : "transparent"
                        border.width: favoritesHeading.isDropTarget ? 1.5 : 0
                        border.color: theme.accent
                        Behavior on color { ColorAnimation { duration: 100 } }
                    }

                    Text {
                        x: 20
                        y: 10
                        text: qsTr("FAVORITES")
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.0
                        color: favoritesHeading.isDropTarget ? theme.accent : Style.muted
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sidebar.favoritesExpanded = !sidebar.favoritesExpanded
                        }
                    }

                    DropArea {
                        id: favoritesHeaderDrop
                        anchors.fill: parent
                        onEntered: drag => {
                            drag.accept(Qt.MoveAction);
                            win.dropTargetPath = ":favorites";
                        }
                        onExited: if (win.dropTargetPath === ":favorites")
                            win.dropTargetPath = "";
                        onDropped: drop => {
                            const sources = backend.dropSources(drop.urls);
                            if (sources.length > 0)
                                backend.pinDropped(sources);
                        }
                    }

                    Glyph {
                        id: addFavorite
                        name: "add"
                        size: 13
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 2
                        color: addFavoriteHover.containsMouse ? theme.accent : Style.secondary

                        ToolTip.visible: addFavoriteHover.containsMouse
                        ToolTip.text: qsTr("Pin this folder")
                        ToolTip.delay: 450

                        MouseArea {
                            id: addFavoriteHover
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.addFavorite()
                        }
                    }
                }

                // Always-ready drop slot when empty or actively dragging.
                Rectangle {
                    id: favoritesHint
                    visible: sidebar.favoritesExpanded && (backend.pins.length === 0 || win.dragActive)
                    width: sidebar.width - 20
                    x: 10
                    height: 32
                    radius: Style.controlRadius
                    readonly property string dropPath: ":favorites"
                    readonly property bool isDropTarget: win.dropTargetPath === ":favorites" || favoritesDrop.containsDrag
                    color: isDropTarget ? Style.dropFill : "transparent"
                    border.width: isDropTarget ? 1.5 : 1
                    border.color: isDropTarget ? theme.accent : Style.hairline
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Text {
                        anchors.centerIn: parent
                        text: qsTr("Drop a folder here")
                        font.pixelSize: 11
                        font.weight: favoritesHint.isDropTarget ? Font.DemiBold : Font.Normal
                        color: favoritesHint.isDropTarget ? theme.accent : Style.muted
                    }

                    DropArea {
                        id: favoritesDrop
                        anchors.fill: parent
                        onEntered: drag => {
                            drag.accept(Qt.MoveAction);
                            win.dropTargetPath = ":favorites";
                        }
                        onExited: if (win.dropTargetPath === ":favorites")
                            win.dropTargetPath = "";
                        onDropped: drop => {
                            const sources = backend.dropSources(drop.urls);
                            if (sources.length > 0)
                                backend.pinDropped(sources);
                        }
                    }
                }

                Repeater {
                    model: sidebar.favoritesExpanded ? backend.pins : []

                    delegate: Item {
                        id: pinRow
                        required property var modelData
                        required property int index
                        width: sidebar.width
                        height: sidebar.rowHeight

                        readonly property bool active: backend.section === "folder" && backend.folder === modelData.path
                        readonly property string dropPath: modelData.path
                        readonly property bool isDropTarget: win.dropTargetPath === pinRow.dropPath || pinDrop.containsDrag

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.controlRadius
                                color: pinRow.isDropTarget ? Style.dropFill
                                     : pinRow.active ? Style.selection
                                     : pinHover.hovered ? Style.hover : "transparent"
                                border.width: pinRow.isDropTarget ? 1.5 : 0
                                border.color: theme.accent
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            Rectangle {
                                width: 3
                                height: parent.height - 13
                                radius: 1.5
                                anchors.left: parent.left
                                anchors.leftMargin: 3
                                anchors.verticalCenter: parent.verticalCenter
                                color: theme.accent
                                opacity: pinRow.active && !pinRow.isDropTarget ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 130 } }
                            }

                            Glyph {
                                id: pinGlyph
                                name: "folder"
                                size: 15
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 11
                                color: pinRow.isDropTarget || pinRow.active ? theme.accent : theme.colors.blue || Style.secondary
                                opacity: pinRow.active || pinRow.isDropTarget ? 1 : 0.85
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: pinGlyph.right
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                text: modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                font.weight: pinRow.active || pinRow.isDropTarget ? Font.DemiBold : Font.Medium
                                color: pinRow.active || pinRow.isDropTarget ? theme.foreground : Style.secondary
                            }
                        }

                        DropArea {
                            id: pinDrop
                            anchors.fill: parent
                            onEntered: drag => {
                                drag.accept(Qt.MoveAction);
                                win.dropTargetPath = pinRow.modelData.path;
                            }
                            onExited: if (win.dropTargetPath === pinRow.modelData.path)
                                win.dropTargetPath = "";
                            onDropped: drop => {
                                const sources = backend.dropSources(drop.urls);
                                if (sources.length > 0)
                                    backend.movePaths(sources, pinRow.modelData.path);
                            }
                        }

                        HoverHandler { id: pinHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    pinMenu.path = pinRow.modelData.path;
                                    pinMenu.pinIndex = pinRow.index;
                                    pinMenu.popup();
                                } else if (mouse.button === Qt.MiddleButton) {
                                    sidebar.openInTab(pinRow.modelData.path);
                                } else {
                                    backend.navigate(pinRow.modelData.path);
                                }
                            }
                        }

                        AppMenu {
                            id: pinMenu
                            property string path: ""
                            property int pinIndex: -1

                            AppMenuItem {
                                text: qsTr("Open in new tab")
                                onTriggered: sidebar.openInTab(pinMenu.path)
                            }
                            AppMenuItem {
                                text: qsTr("Open in split pane")
                                onTriggered: sidebar.openInSplit(pinMenu.path)
                            }
                            AppMenuSeparator {}
                            AppMenuItem {
                                text: qsTr("Move up")
                                enabled: pinMenu.pinIndex > 0
                                onTriggered: backend.movePin(pinMenu.pinIndex, pinMenu.pinIndex - 1)
                            }
                            AppMenuItem {
                                text: qsTr("Move down")
                                enabled: pinMenu.pinIndex >= 0 && pinMenu.pinIndex < backend.pins.length - 1
                                onTriggered: backend.movePin(pinMenu.pinIndex, pinMenu.pinIndex + 1)
                            }
                            AppMenuSeparator {}
                            AppMenuItem {
                                text: qsTr("Open in terminal")
                                onTriggered: backend.openTerminal(pinMenu.path)
                            }
                            AppMenuItem {
                                text: qsTr("Copy path")
                                onTriggered: backend.copyPath(pinMenu.path)
                            }
                            AppMenuItem {
                                text: qsTr("Unpin")
                                onTriggered: backend.unpin(pinMenu.path)
                            }
                        }
                    }
                }

                // LIBRARY SHELVES (collapsible).
                SectionHeading {
                    label: qsTr("LIBRARY")
                    expanded: sidebar.shelvesExpanded
                    onToggled: sidebar.shelvesExpanded = !sidebar.shelvesExpanded
                }

                Repeater {
                    model: sidebar.shelvesExpanded ? backend.shelves : []

                    delegate: NavRow {
                        required property var modelData
                        sectionKey: modelData.key
                        label: modelData.label
                        icon: modelData.key
                        iconTint: Style.categoryColor(modelData.key)
                        trailing: modelData.count > 0 ? String(modelData.count) : ""
                    }
                }

                // TOOLS (collapsible, focused on Hylla's real utilities + Trash).
                SectionHeading {
                    label: qsTr("TOOLS")
                    expanded: sidebar.toolsExpanded
                    onToggled: sidebar.toolsExpanded = !sidebar.toolsExpanded
                }

                NavRow {
                    shown: sidebar.toolsExpanded
                    sectionKey: "storage"
                    label: qsTr("Storage")
                    icon: "storage"
                    trailing: backend.sizeText(backend.libraryBytes)
                }
                NavRow {
                    shown: sidebar.toolsExpanded
                    sectionKey: "duplicates"
                    label: qsTr("Duplicates")
                    icon: "duplicates"
                    trailing: backend.duplicatesTotalText !== "0 B" ? backend.duplicatesTotalText : ""
                }
                NavRow {
                    shown: sidebar.toolsExpanded
                    sectionKey: "cleanup"
                    label: qsTr("Clean Up")
                    icon: "cleanup"
                    trailing: backend.reclaimableText !== "0 B" ? backend.reclaimableText : ""
                }
                NavRow {
                    shown: sidebar.toolsExpanded
                    sectionKey: "trash"
                    label: qsTr("Trash")
                    icon: "trash"
                    dropPath: ":trash"
                    dangerDrop: true
                    trailing: backend.trashCount > 0 ? String(backend.trashCount) : ""
                }

                // Opt-in NETWORK & CLOUD section: completely hidden until the
                // user turns on Network shares, Tailnet or Cloud in Computer.
                Item {
                    visible: sidebar.hasNetworkSection
                    width: sidebar.width
                    height: visible ? 28 : 0

                    Text {
                        x: 20
                        y: 10
                        text: qsTr("NETWORK & CLOUD")
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.0
                        color: Style.muted
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sidebar.networkExpanded = !sidebar.networkExpanded
                        }
                    }

                    Glyph {
                        name: "add"
                        size: 13
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: 2
                        color: addSrvHover.containsMouse ? theme.accent : Style.secondary

                        ToolTip.visible: addSrvHover.containsMouse
                        ToolTip.text: qsTr("Connect to server…")
                        ToolTip.delay: 450

                        MouseArea {
                            id: addSrvHover
                            anchors.fill: parent
                            anchors.margins: -8
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sidebar.connectServerAsked()
                        }
                    }
                }

                // Mounted & saved Network shares (SMB/SFTP/WebDAV/FTP).
                Repeater {
                    model: sidebar.hasNetworkSection && sidebar.networkExpanded && backend.networkEnabled ? backend.networkLocations : []

                    delegate: Item {
                        id: netRow
                        required property var modelData
                        width: sidebar.width
                        height: sidebar.rowHeight
                        readonly property bool active: backend.section === "folder" && modelData.path && backend.folder === modelData.path

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.controlRadius
                                color: netRow.active ? Style.selection
                                     : netHover.hovered ? Style.hover : "transparent"
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }
                            Glyph {
                                id: netGlyph
                                name: "server"
                                size: 14
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 11
                                color: netRow.active || netRow.modelData.mounted ? theme.accent : Style.muted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: netGlyph.right
                                anchors.leftMargin: 10
                                anchors.right: ejectBtn.left
                                anchors.rightMargin: 6
                                text: netRow.modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                font.weight: netRow.active ? Font.DemiBold : Font.Medium
                                color: netRow.active ? theme.foreground : Style.secondary
                            }
                            Glyph {
                                id: ejectBtn
                                visible: netRow.modelData.mounted === true
                                name: "eject"
                                size: 12
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                color: ejectHover.containsMouse ? theme.foreground : Style.muted
                                MouseArea {
                                    id: ejectHover
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.unmountLocation(netRow.modelData.path || netRow.modelData.uri)
                                }
                            }
                        }

                        HoverHandler { id: netHover }
                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: netRow.modelData.mounted ? 28 : 0
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    netMenu.entry = netRow.modelData;
                                    netMenu.popup();
                                } else {
                                    backend.openNetworkLocation(netRow.modelData.uri, netRow.modelData.path || "");
                                }
                            }
                        }

                        AppMenu {
                            id: netMenu
                            property var entry: ({})
                            AppMenuItem {
                                text: qsTr("Open")
                                onTriggered: backend.openNetworkLocation(netMenu.entry.uri || "", netMenu.entry.path || "")
                            }
                            AppMenuItem {
                                visible: netMenu.entry.mounted === true
                                height: visible ? implicitHeight : 0
                                text: qsTr("Disconnect")
                                onTriggered: backend.unmountLocation(netMenu.entry.path || netMenu.entry.uri || "")
                            }
                            AppMenuItem {
                                visible: netMenu.entry.saved === true
                                height: visible ? implicitHeight : 0
                                text: qsTr("Remove server")
                                onTriggered: backend.removeServer(netMenu.entry.uri || "")
                            }
                        }
                    }
                }

                // Online Tailnet peers (1-click SFTP mount).
                Repeater {
                    model: sidebar.hasNetworkSection && sidebar.networkExpanded && backend.tailnetEnabled ? backend.tailnetPeers : []

                    delegate: Item {
                        id: peerRow
                        required property var modelData
                        width: sidebar.width
                        height: sidebar.rowHeight
                        opacity: peerRow.modelData.online ? 1 : 0.5

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.controlRadius
                                color: peerHover.hovered ? Style.hover : "transparent"
                            }
                            Rectangle {
                                id: peerDot
                                width: 7; height: 7; radius: 3.5
                                anchors.left: parent.left; anchors.leftMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                color: peerRow.modelData.online ? (theme.colors.green || theme.accent) : Style.muted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: peerDot.right
                                anchors.leftMargin: 10
                                anchors.right: peerOs.left
                                anchors.rightMargin: 6
                                text: peerRow.modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                color: Style.secondary
                            }
                            Text {
                                id: peerOs
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                text: peerRow.modelData.os || ""
                                font.pixelSize: 9
                                color: Style.muted
                            }
                        }

                        HoverHandler { id: peerHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.openNetworkLocation(peerRow.modelData.uri, peerRow.modelData.path || "")
                        }
                    }
                }

                // Cloud services (Dropbox, Nextcloud, OneDrive, Google Drive, rclone…).
                Repeater {
                    model: sidebar.hasNetworkSection && sidebar.networkExpanded && backend.cloudEnabled ? backend.cloudServices : []

                    delegate: Item {
                        id: cloudRow
                        required property var modelData
                        width: sidebar.width
                        height: sidebar.rowHeight
                        readonly property bool active: backend.section === "folder" && modelData.kind === "local" && backend.folder === modelData.target

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.controlRadius
                                color: cloudRow.active ? Style.selection
                                     : cloudHover.hovered ? Style.hover : "transparent"
                            }
                            Glyph {
                                id: cloudGlyph
                                name: "cloud"
                                size: 14
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 11
                                color: cloudRow.active ? theme.accent : Style.categoryColor("music")
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: cloudGlyph.right
                                anchors.leftMargin: 10
                                anchors.right: cloudEject.visible ? cloudEject.left : parent.right
                                anchors.rightMargin: cloudEject.visible ? 6 : 10
                                text: cloudRow.modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                font.weight: cloudRow.active ? Font.DemiBold : Font.Medium
                                color: cloudRow.active ? theme.foreground : Style.secondary
                            }
                            Glyph {
                                id: cloudEject
                                visible: cloudRow.modelData.kind === "rclone" && cloudRow.modelData.mounted === true
                                name: "eject"
                                size: 12
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                color: ceHover.containsMouse ? theme.foreground : Style.muted
                                MouseArea {
                                    id: ceHover
                                    anchors.fill: parent
                                    anchors.margins: -6
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.unmountCloudService(cloudRow.modelData.name)
                                }
                            }
                        }

                        HoverHandler { id: cloudHover }
                        MouseArea {
                            anchors.fill: parent
                            anchors.rightMargin: cloudRow.modelData.kind === "rclone" && cloudRow.modelData.mounted ? 28 : 0
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    cloudMenu.entry = cloudRow.modelData;
                                    cloudMenu.popup();
                                } else {
                                    backend.openCloudService(cloudRow.modelData.kind, cloudRow.modelData.target);
                                }
                            }
                        }

                        AppMenu {
                            id: cloudMenu
                            property var entry: ({})
                            AppMenuItem {
                                text: qsTr("Open")
                                onTriggered: backend.openCloudService(cloudMenu.entry.kind || "", cloudMenu.entry.target || "")
                            }
                            AppMenuItem {
                                visible: cloudMenu.entry.kind === "rclone" && cloudMenu.entry.mounted === true
                                height: visible ? implicitHeight : 0
                                text: qsTr("Disconnect")
                                onTriggered: backend.unmountCloudService(cloudMenu.entry.name || "")
                            }
                            AppMenuItem {
                                visible: cloudMenu.entry.kind === "rclone"
                                height: visible ? implicitHeight : 0
                                text: qsTr("Remove cloud drive")
                                onTriggered: backend.removeCloudService(cloudMenu.entry.target || "")
                            }
                        }
                    }
                }

                SectionHeading {
                    label: qsTr("WORKSPACES")
                    shown: backend.workspaces.length > 0
                    collapsible: false
                }

                Repeater {
                    model: backend.workspaces

                    delegate: Item {
                        id: wsRow
                        required property var modelData
                        width: sidebar.width
                        height: sidebar.rowHeight

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.controlRadius
                                color: wsHover.hovered ? Style.hover : "transparent"
                            }
                            Glyph {
                                id: wsGlyph
                                name: "split"
                                size: 14
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 11
                                color: theme.accent
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: wsGlyph.right
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                text: modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: Style.secondary
                            }
                        }

                        HoverHandler { id: wsHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    wsMenu.wsName = wsRow.modelData.name;
                                    wsMenu.popup();
                                } else {
                                    sidebar.workspaceChosen(wsRow.modelData);
                                }
                            }
                        }

                        AppMenu {
                            id: wsMenu
                            property string wsName: ""
                            AppMenuItem {
                                text: qsTr("Remove workspace")
                                onTriggered: backend.removeWorkspace(wsMenu.wsName)
                            }
                        }
                    }
                }

                SectionHeading {
                    label: qsTr("SEARCHES")
                    shown: backend.searches.length > 0
                    collapsible: false
                }

                Repeater {
                    model: backend.searches

                    delegate: Item {
                        id: searchRow
                        required property var modelData
                        width: sidebar.width
                        height: sidebar.rowHeight

                        readonly property bool active: backend.query === modelData.query && backend.section === "search"

                        Item {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.controlRadius
                                color: searchRow.active ? Style.selection
                                     : searchHover.hovered ? Style.hover : "transparent"
                                Behavior on color { ColorAnimation { duration: 110 } }
                            }

                            Glyph {
                                id: searchGlyph
                                name: "search"
                                size: 14
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: parent.left
                                anchors.leftMargin: 11
                                color: searchRow.active ? theme.accent : Style.secondary
                                opacity: searchRow.active ? 1 : 0.85
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.left: searchGlyph.right
                                anchors.leftMargin: 10
                                anchors.right: parent.right
                                anchors.rightMargin: 10
                                text: modelData.name
                                elide: Text.ElideMiddle
                                font.pixelSize: 12
                                font.weight: searchRow.active ? Font.DemiBold : Font.Medium
                                color: searchRow.active ? theme.foreground : Style.secondary
                            }
                        }

                        HoverHandler { id: searchHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton) {
                                    searchMenu.name = searchRow.modelData.name;
                                    searchMenu.popup();
                                } else {
                                    backend.openSearch(searchRow.modelData.query);
                                }
                            }
                        }

                        AppMenu {
                            id: searchMenu
                            property string name: ""

                            AppMenuItem {
                                text: qsTr("Forget this search")
                                onTriggered: backend.removeSearch(searchMenu.name)
                            }
                        }
                    }
                }

                Item { width: 1; height: 12 }
            }
        }

        // Compact disk meter + library summary anchored cleanly at the bottom.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Style.hairline
            }

            Column {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                Item {
                    width: parent.width
                    height: 3

                    Rectangle {
                        anchors.fill: parent
                        radius: 1.5
                        color: Style.hairline
                    }
                    Rectangle {
                        height: parent.height
                        radius: 1.5
                        width: backend.diskTotal > 0
                               ? Math.max(4, parent.width * Math.min(1, 1 - backend.diskFree / backend.diskTotal))
                               : 0
                        color: theme.accent
                        opacity: 0.78
                    }
                }

                Text {
                    width: parent.width
                    text: qsTr("%n files", "", backend.totalFiles - backend.appCount) + " · "
                          + backend.sizeText(backend.libraryBytes) + " · " + backend.sizeText(backend.diskFree) + " " + qsTr("free")
                    font.pixelSize: 10
                    color: Style.muted
                    elide: Text.ElideRight
                }
            }
        }
    }

    Rectangle {
        width: 1
        height: parent.height
        anchors.right: parent.right
        color: Style.hairline
    }
}
