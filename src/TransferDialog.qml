import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// Full-filesystem Transfer Picker ("Transfer to folder…"): move or copy 1 or
// 100 selected files to ANY folder on the machine (local disks, USB drives,
// Favorites, Cloud & Network mounts, or any typed path), with on-the-fly new
// folder creation.
Item {
    id: transfer

    property var sourcePaths: []
    property bool copyMode: false // false = Move, true = Copy
    property string currentDir: backend.homePath
    property var folders: []
    property string filterText: ""
    property bool creatingFolder: false

    signal closeAsked()

    readonly property var filteredFolders: {
        const q = filterText.trim().toLowerCase();
        if (q === "")
            return folders;
        return folders.filter(function (f) {
            return f.name.toLowerCase().indexOf(q) >= 0;
        });
    }

    function openFor(paths, startCopy) {
        sourcePaths = paths || [];
        copyMode = startCopy === true;
        creatingFolder = false;
        filterText = "";
        folderSearch.text = "";
        const start = backend.section === "folder" && backend.folder !== "" ? backend.folder : backend.homePath;
        browse(start);
    }

    function browse(path) {
        if (!path || path === "")
            return;
        currentDir = path;
        destPathField.text = path;
        filterText = "";
        folderSearch.text = "";
        creatingFolder = false;
        folders = backend.subfolders(path);
    }

    function commitTransfer() {
        if (sourcePaths.length === 0 || currentDir === "")
            return;
        if (copyMode)
            backend.copyPathsTo(sourcePaths, currentDir);
        else
            backend.movePaths(sourcePaths, currentDir);
        transfer.closeAsked();
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Header: what's being transferred + Move / Copy segmented toggle.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 60

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 16
                spacing: 12

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        text: transfer.sourcePaths.length === 1
                              ? qsTr("Transfer “%1”").arg(backend.fileName(transfer.sourcePaths[0]))
                              : qsTr("Transfer %n files", "", transfer.sourcePaths.length)
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: theme.foreground
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                    Text {
                        text: backend.sizeForPaths(transfer.sourcePaths) + " · " + qsTr("Choose any folder on this machine")
                        font.pixelSize: 11
                        color: Style.muted
                    }
                }

                // Move / Copy segmented toggle
                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: moveCopyRow.implicitWidth + 8
                    radius: Style.controlRadius
                    color: Style.control
                    border.width: 1
                    border.color: Style.border

                    Row {
                        id: moveCopyRow
                        anchors.centerIn: parent
                        spacing: 2

                        Rectangle {
                            height: 24; width: mvTxt.implicitWidth + 18; radius: Style.smallRadius
                            color: !transfer.copyMode ? theme.accent : "transparent"
                            Text { id: mvTxt; anchors.centerIn: parent; text: qsTr("Move"); font.pixelSize: 11; font.weight: !transfer.copyMode ? Font.DemiBold : Font.Medium; color: !transfer.copyMode ? theme.accentForeground : Style.secondary }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: transfer.copyMode = false }
                        }
                        Rectangle {
                            height: 24; width: cpTxt.implicitWidth + 18; radius: Style.smallRadius
                            color: transfer.copyMode ? theme.accent : "transparent"
                            Text { id: cpTxt; anchors.centerIn: parent; text: qsTr("Copy"); font.pixelSize: 11; font.weight: transfer.copyMode ? Font.DemiBold : Font.Medium; color: transfer.copyMode ? theme.accentForeground : Style.secondary }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: transfer.copyMode = true }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: Style.smallRadius
                    color: clTrH.containsMouse ? Style.hover : "transparent"
                    Glyph { anchors.centerIn: parent; name: "close"; size: 14; color: Style.secondary }
                    MouseArea { id: clTrH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: transfer.closeAsked() }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // Body: Quick-jump sidebar on the left + full filesystem folder browser on the right.
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Left Quick-Jump Rail (Favorites, Volumes, Cloud & Standard folders)
            Rectangle {
                Layout.preferredWidth: 204
                Layout.fillHeight: true
                color: Style.sunken

                Flickable {
                    anchors.fill: parent
                    clip: true
                    contentHeight: railCol.implicitHeight + 20
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    Column {
                        id: railCol
                        width: parent.width
                        topPadding: 10
                        spacing: 2

                        component RailItem: Item {
                            id: ri
                            required property string label
                            required property string targetPath
                            property string icon: "folder"
                            readonly property bool active: transfer.currentDir === targetPath
                            width: railCol.width
                            height: 29

                            Rectangle {
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                radius: Style.smallRadius
                                color: ri.active ? Style.selection : riH.hovered ? Style.hover : "transparent"
                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 8
                                    Glyph { name: ri.icon; size: 13; color: ri.active ? theme.accent : Style.secondary }
                                    Text { Layout.fillWidth: true; text: ri.label; font.pixelSize: 11; font.weight: ri.active ? Font.DemiBold : Font.Normal; color: ri.active ? theme.foreground : Style.secondary; elide: Text.ElideMiddle }
                                }
                            }
                            HoverHandler { id: riH }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: transfer.browse(ri.targetPath) }
                        }

                        Text { x: 18; height: 22; verticalAlignment: Text.AlignBottom; text: qsTr("PLACES"); font.pixelSize: 9; font.weight: Font.DemiBold; font.letterSpacing: 1.0; color: Style.muted }
                        RailItem { label: qsTr("Home"); targetPath: backend.homePath; icon: "home" }
                        RailItem { label: qsTr("Downloads"); targetPath: backend.downloadsPath; icon: "download" }
                        RailItem { label: qsTr("Documents"); targetPath: backend.homePath + "/Documents"; icon: "documents" }
                        RailItem { label: qsTr("Pictures"); targetPath: backend.homePath + "/Pictures"; icon: "images" }
                        RailItem { label: qsTr("Videos"); targetPath: backend.homePath + "/Videos"; icon: "videos" }
                        RailItem { label: qsTr("Music"); targetPath: backend.homePath + "/Music"; icon: "music" }
                        RailItem { label: qsTr("File system"); targetPath: "/"; icon: "disk" }

                        Text { visible: backend.pins.length > 0; x: 18; height: 24; verticalAlignment: Text.AlignBottom; text: qsTr("FAVORITES"); font.pixelSize: 9; font.weight: Font.DemiBold; font.letterSpacing: 1.0; color: Style.muted }
                        Repeater {
                            model: backend.pins
                            RailItem {
                                required property var modelData
                                label: modelData.name
                                targetPath: modelData.path
                                icon: "folder"
                            }
                        }

                        Text { visible: backend.places.length > 2 || backend.remotePlaces.length > 0; x: 18; height: 24; verticalAlignment: Text.AlignBottom; text: qsTr("DRIVES & CLOUD"); font.pixelSize: 9; font.weight: Font.DemiBold; font.letterSpacing: 1.0; color: Style.muted }
                        Repeater {
                            model: backend.places
                            RailItem {
                                required property var modelData
                                visible: modelData.mounted !== false && modelData.path !== "" && modelData.path !== "/" && modelData.path !== backend.homePath
                                height: visible ? 29 : 0
                                label: modelData.name
                                targetPath: modelData.path
                                icon: "disk"
                            }
                        }
                        Repeater {
                            model: backend.remotePlaces
                            RailItem {
                                required property var modelData
                                label: modelData.name
                                targetPath: modelData.path
                                icon: modelData.driveType === "cloud" ? "cloud" : "server"
                            }
                        }
                    }
                }

                Rectangle { anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.right: parent.right; width: 1; color: Style.hairline }
            }

            // Right Full-Filesystem Folder Browser
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Path bar + Up + Filter + New folder
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 6

                        Rectangle {
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: Style.smallRadius
                            color: upTrH.containsMouse ? Style.hover : Style.control
                            border.width: 1; border.color: Style.border
                            opacity: transfer.currentDir !== "/" ? 1 : 0.4
                            Glyph { anchors.centerIn: parent; name: "back"; size: 14; color: theme.foreground }
                            MouseArea {
                                id: upTrH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                enabled: transfer.currentDir !== "/"
                                onClicked: transfer.browse(backend.parentFolder(transfer.currentDir))
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            radius: Style.controlRadius
                            color: Style.control
                            border.width: 1
                            border.color: destPathField.activeFocus ? theme.accent : Style.border

                            TextField {
                                id: destPathField
                                anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9
                                color: theme.foreground
                                font.pixelSize: 11
                                font.family: "monospace"
                                background: Item {}
                                padding: 0
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                onAccepted: {
                                    let p = text.trim();
                                    if (p === "~" || p.indexOf("~/") === 0)
                                        p = backend.homePath + p.substring(1);
                                    if (backend.isFolder(p))
                                        transfer.browse(p);
                                    else
                                        backend.showMessage(qsTr("There is no folder called %1").arg(p));
                                }
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 126
                            Layout.preferredHeight: 30
                            radius: Style.controlRadius
                            color: Style.control
                            border.width: 1
                            border.color: folderSearch.activeFocus ? theme.accent : Style.border

                            TextField {
                                id: folderSearch
                                anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9
                                color: theme.foreground
                                font.pixelSize: 11
                                background: Item {}
                                padding: 0
                                verticalAlignment: TextInput.AlignVCenter
                                onTextEdited: transfer.filterText = text
                            }
                            Text {
                                anchors.left: parent.left; anchors.leftMargin: 9; anchors.verticalCenter: parent.verticalCenter
                                visible: folderSearch.text === ""
                                text: qsTr("Filter…")
                                font.pixelSize: 11; color: Style.muted
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: Style.smallRadius
                            color: nfTrH.containsMouse ? Style.controlHover : Style.control
                            border.width: 1; border.color: Style.border
                            Glyph { anchors.centerIn: parent; name: "add"; size: 14; color: theme.accent }
                            ToolTip.visible: nfTrH.containsMouse
                            ToolTip.text: qsTr("New folder here")
                            ToolTip.delay: 350
                            MouseArea {
                                id: nfTrH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    transfer.creatingFolder = !transfer.creatingFolder;
                                    if (transfer.creatingFolder) {
                                        newFolderName.text = "";
                                        newFolderName.forceActiveFocus();
                                    }
                                }
                            }
                        }
                    }

                    Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
                }

                // Inline new folder row when user clicks '+'
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: transfer.creatingFolder ? 42 : 0
                    visible: transfer.creatingFolder

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 30; radius: Style.controlRadius
                            color: Style.selection; border.width: 1; border.color: theme.accent
                            TextField {
                                id: newFolderName
                                anchors.fill: parent; anchors.leftMargin: 9; anchors.rightMargin: 9
                                color: theme.foreground
                                font.pixelSize: 12
                                background: Item {}
                                padding: 0
                                verticalAlignment: TextInput.AlignVCenter
                                onAccepted: {
                                    const nm = text.trim();
                                    if (nm !== "" && backend.createFolderIn(transfer.currentDir, nm)) {
                                        transfer.browse(transfer.currentDir + (transfer.currentDir === "/" ? "" : "/") + nm);
                                    }
                                }
                            }
                            Text {
                                anchors.left: parent.left; anchors.leftMargin: 9; anchors.verticalCenter: parent.verticalCenter
                                visible: newFolderName.text === ""
                                text: qsTr("New folder name…")
                                font.pixelSize: 12; color: Style.muted
                            }
                        }
                        Rectangle {
                            Layout.preferredHeight: 30; Layout.preferredWidth: mkTxt.implicitWidth + 18; radius: Style.smallRadius
                            color: theme.accent
                            Text { id: mkTxt; anchors.centerIn: parent; text: qsTr("Create"); font.pixelSize: 11; font.weight: Font.DemiBold; color: theme.accentForeground }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const nm = newFolderName.text.trim();
                                    if (nm !== "" && backend.createFolderIn(transfer.currentDir, nm))
                                        transfer.browse(transfer.currentDir + (transfer.currentDir === "/" ? "" : "/") + nm);
                                }
                            }
                        }
                    }
                    Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
                }

                // Subfolders list
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ListView {
                        id: dirList
                        anchors.fill: parent
                        topMargin: 6
                        bottomMargin: 6
                        clip: true
                        spacing: 2
                        model: transfer.filteredFolders
                        boundsBehavior: Flickable.StopAtBounds
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                        delegate: Item {
                            id: dRow
                            required property var modelData
                            width: dirList.width
                            height: 32

                            Rectangle {
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                radius: Style.smallRadius
                                color: dHover.hovered ? Style.hover : "transparent"

                                RowLayout {
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 9
                                    Glyph { name: "folder"; size: 14; color: theme.accent }
                                    Text { Layout.fillWidth: true; text: dRow.modelData.name; font.pixelSize: 12; color: theme.foreground; elide: Text.ElideMiddle }
                                    Text { text: "›"; font.pixelSize: 13; color: Style.muted }
                                }
                            }
                            HoverHandler { id: dHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: transfer.browse(dRow.modelData.path)
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: transfer.filteredFolders.length === 0
                        text: transfer.filterText !== "" ? qsTr("No matching folders") : qsTr("No subfolders — transfer directly into this folder")
                        font.pixelSize: 11
                        color: Style.muted
                    }
                }
            }
        }

        // Footer: destination readout + Cancel + Move/Copy here
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            color: Style.sunken
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 10

                Glyph { name: "folder"; size: 13; color: theme.accent }
                Text {
                    Layout.fillWidth: true
                    text: "→ " + transfer.currentDir
                    font.pixelSize: 11
                    font.family: "monospace"
                    color: Style.secondary
                    elide: Text.ElideMiddle
                }

                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: ctTxt.implicitWidth + 22; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: Style.border
                    Text { id: ctTxt; anchors.centerIn: parent; text: qsTr("Cancel"); font.pixelSize: 12; color: theme.foreground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: transfer.closeAsked() }
                }

                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: okTrTxt.implicitWidth + 28; radius: Style.controlRadius
                    color: okTrH.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent
                    Text {
                        id: okTrTxt
                        anchors.centerIn: parent
                        text: transfer.copyMode ? qsTr("Copy here") : qsTr("Move here")
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: theme.accentForeground
                    }
                    MouseArea { id: okTrH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: transfer.commitTransfer() }
                }
            }
        }
    }
}
