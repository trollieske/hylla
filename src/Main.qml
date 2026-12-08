import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import "style"

// The window: a sidebar, the section in the middle, the file you are on at the
// right. Everything the keyboard can do is in one place here, so a key never
// means two things depending on where the pointer is.
ApplicationWindow {
    id: win
    width: 1180
    height: 760
    minimumWidth: 820
    minimumHeight: 520
    visible: true
    title: "Shelf"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color muted: Style.secondary
    // Files picked out one at a time with Ctrl, or a run of them with Shift.
    property var picked: ({})
    readonly property bool typing: searchField.activeFocus

    function pathIsPicked(path) {
        return win.picked[path] === true;
    }

    function pickRow(row, modifiers) {
        const path = backend.pathAt(row);
        if (path === "")
            return;
        let next = Object.assign({}, win.picked);
        if (modifiers & Qt.ShiftModifier) {
            const from = Math.min(backend.selectedIndex, row);
            const to = Math.max(backend.selectedIndex, row);
            for (let i = from; i <= to; ++i) {
                const one = backend.pathAt(i);
                if (one !== "")
                    next[one] = true;
            }
        } else if (modifiers & Qt.ControlModifier) {
            if (next[path])
                delete next[path];
            else
                next[path] = true;
        } else {
            next = {};
            next[path] = true;
        }
        win.picked = next;
        backend.select(row);
    }

    function pickedPaths() {
        const paths = Object.keys(win.picked);
        return paths.length > 0 ? paths : (backend.current.path ? [backend.current.path] : []);
    }

    function askRename() {
        if (backend.current.isApp === true)
            return;
        renameField.text = backend.current.name || "";
        renameDialog.open();
    }

    function focusSearch() {
        searchField.forceActiveFocus();
        searchField.selectAll();
    }

    Connections {
        target: backend
        function onViewChanged() { win.picked = ({}); }
    }

    RowLayout {
        id: root
        anchors.fill: parent
        spacing: 0
        focus: true

        Sidebar {
            Layout.preferredWidth: 236
            Layout.fillHeight: true
            onChosen: section => backend.setSection(section)
        }

        // Everything above the section: where you are, what you are looking
        // for, and how it is laid out.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 68
            Layout.leftMargin: 20
            Layout.rightMargin: 20
            spacing: 12

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: Math.min(6, theme.radius)
                visible: backend.canGoBack || backend.view !== "home"
                color: hoverBack.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.08) : "transparent"
                Glyph {
                    anchors.centerIn: parent
                    name: "back"
                    size: 17
                    color: theme.foreground
                }
                HoverHandler { id: hoverBack }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.goBack()
                }
            }

            ColumnLayout {
                id: heading
                spacing: 1
                // The heading takes the room its own text needs, but gives way
                // in a narrow window to the search and the buttons.
                Layout.preferredWidth: Math.min(Math.max(heading.implicitWidth, 120), win.width * 0.34)
                Layout.maximumWidth: 460

                Text {
                    Layout.fillWidth: true
                    text: backend.title !== "" ? backend.title : qsTr("Home")
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: backend.subtitle
                    font.pixelSize: 11
                    color: win.muted
                    elide: Text.ElideMiddle
                    visible: text !== "" && backend.section !== "folder"
                }

                // Inside a folder, the path itself is the way back up.
                Row {
                    id: crumbs
                    Layout.fillWidth: true
                    spacing: 4
                    visible: backend.section === "folder"

                    readonly property var parts: {
                        const all = backend.folder.split("/").filter(function (part) { return part !== ""; });
                        return all;
                    }

                    Repeater {
                        model: crumbs.parts

                        delegate: Row {
                            required property int index
                            required property string modelData
                            spacing: 4

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: index === 0 ? "/" + modelData : modelData
                                font.pixelSize: 11
                                color: crumbHover.hovered ? theme.accent : win.muted
                                HoverHandler { id: crumbHover }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: index < crumbs.parts.length - 1
                                text: "›"
                                font.pixelSize: 11
                                color: win.muted
                                opacity: 0.6
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    let path = "";
                                    for (let i = 0; i <= index; ++i)
                                        path += "/" + crumbs.parts[i];
                                    backend.navigate(path);
                                }
                            }
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }

            // The search: one field, and what it understood underneath.
            Rectangle {
                id: searchBox
                Layout.preferredWidth: Math.max(150, Math.min(380, win.width * 0.28))
                Layout.preferredHeight: 34
                radius: Math.min(8, theme.radius)
                color: searchField.activeFocus ? theme.colors.selection
                     : hoverSearch.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.09)
                                           : (Style.panel)
                border.width: searchField.activeFocus ? 1 : 0
                border.color: theme.accent

                Glyph {
                    id: searchGlyph
                    name: "search"
                    size: 15
                    anchors.left: parent.left
                    anchors.leftMargin: 11
                    anchors.verticalCenter: parent.verticalCenter
                    color: win.muted
                }

                TextField {
                    id: searchField
                    objectName: "searchField"
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 8
                    anchors.right: clearGlyph.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.foreground
                    font.pixelSize: 12
                    background: Item {}
                    padding: 0
                    selectByMouse: true
                    onTextEdited: backend.setQuery(text)
                    onAccepted: backend.setQuery(text)
                    Keys.onEscapePressed: backend.clearQuery()
                    Connections {
                        target: backend
                        function onQueryChanged() {
                            if (searchField.text !== backend.query)
                                searchField.text = backend.query;
                        }
                    }
                }

                // Material floats a TextField's placeholder up as a label, so
                // the hint is a text of its own that simply goes away.
                Text {
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 8
                    anchors.right: clearGlyph.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Search: pdfs from last week")
                    font.pixelSize: 12
                    color: win.muted
                    elide: Text.ElideRight
                    visible: searchField.text === "" && !searchField.activeFocus
                }

                Glyph {
                    id: clearGlyph
                    name: "close"
                    size: 13
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    color: win.muted
                    visible: searchField.text !== ""
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.clearQuery();
                            searchField.forceActiveFocus();
                        }
                    }
                }

                HoverHandler { id: hoverSearch }
                MouseArea {
                    anchors.fill: parent
                    onClicked: searchField.forceActiveFocus()
                }
            }

            // How the files are laid out.
            Rectangle {
                Layout.preferredHeight: 34
                Layout.preferredWidth: 70
                radius: Math.min(8, theme.radius)
                color: Style.panel

                Row {
                    anchors.centerIn: parent
                    spacing: 2

                    Rectangle {
                        width: 32
                        height: 28
                        radius: Math.min(5, theme.radius)
                        color: backend.layout === "grid" ? theme.colors.selection : "transparent"
                        Glyph {
                            anchors.centerIn: parent
                            name: "grid"
                            size: 15
                            color: backend.layout === "grid" ? theme.foreground : win.muted
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.setLayout("grid")
                        }
                    }
                    Rectangle {
                        width: 32
                        height: 28
                        radius: Math.min(5, theme.radius)
                        color: backend.layout === "list" ? theme.colors.selection : "transparent"
                        Glyph {
                            anchors.centerIn: parent
                            name: "list"
                            size: 15
                            color: backend.layout === "list" ? theme.foreground : win.muted
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.setLayout("list")
                        }
                    }
                }
            }

            // Sorting, and the inspector, as two small buttons.
            Rectangle {
                id: sortButton
                Layout.preferredHeight: 34
                Layout.preferredWidth: win.width < 1100 ? 34 : sortLabel.implicitWidth + 44
                radius: Math.min(8, theme.radius)
                color: hoverSort.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.09)
                                         : (Style.panel)

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Glyph {
                        name: "sort"
                        size: 15
                        anchors.verticalCenter: parent.verticalCenter
                        color: win.muted
                    }
                    Text {
                        id: sortLabel
                        anchors.verticalCenter: parent.verticalCenter
                        visible: win.width >= 1100
                        text: backend.sortLabel
                        font.pixelSize: 11
                        color: theme.foreground
                    }
                }
                HoverHandler { id: hoverSort }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sortMenu.popup()
                }
            }

            Rectangle {
                Layout.preferredHeight: 34
                Layout.preferredWidth: 34
                radius: Math.min(8, theme.radius)
                color: backend.inspector ? theme.colors.selection : hoverInspector.hovered ? Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.09) : (Style.panel)

                Glyph {
                    anchors.centerIn: parent
                    name: "info"
                    size: 16
                    color: backend.inspector ? theme.foreground : win.muted
                }
                HoverHandler { id: hoverInspector }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.toggleInspector()
                }
            }
        }

        // What the search understood, as chips you can take back out.
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.preferredHeight: backend.chips.length > 0 ? 34 : 0
            spacing: 6
            visible: backend.chips.length > 0

            Repeater {
                model: backend.chips

                delegate: Rectangle {
                    id: chip
                    required property int index
                    required property var modelData
                    width: chipRow.implicitWidth + 18
                    height: 26
                    radius: 13
                    color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                    border.width: 1
                    border.color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.4)

                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.label
                            font.pixelSize: 11
                            color: theme.foreground
                        }
                        Glyph {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "close"
                            size: 10
                            color: win.muted
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -5
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.removeChip(chip.index)
                            }
                        }
                    }
                }
            }
        }

        // The section itself, and the file you are on beside it.
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.leftMargin: 0

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    // In the trash, the two things you can do are said out loud.
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: backend.inTrash ? 48 : 0
                        visible: backend.inTrash
                        color: Style.panel

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 24
                            anchors.rightMargin: 20
                            spacing: 10

                            Glyph {
                                name: "trash"
                                size: 16
                                color: theme.colors.red || theme.accent
                            }
                            Text {
                                text: qsTr("Everything here was moved to the trash. Nothing is gone for good yet.")
                                font.pixelSize: 11
                                color: Style.secondary
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                            }
                            Button {
                                text: qsTr("Put back")
                                font.pixelSize: 11
                                Material.roundedScale: theme.radius
                                focusPolicy: Qt.NoFocus
                                enabled: backend.fileCount > 0
                                onClicked: backend.restorePaths(win.pickedPaths())
                            }
                            Button {
                                id: emptyTrashButton
                                text: qsTr("Empty the trash")
                                font.pixelSize: 11
                                highlighted: true
                                Material.roundedScale: theme.radius
                                focusPolicy: Qt.NoFocus
                                onClicked: backend.emptyTrash()
                                contentItem: Text {
                                    text: emptyTrashButton.text
                                    font: emptyTrashButton.font
                                    color: theme.accentForeground
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                            }
                        }
                    }

                    StackLayout {
                        id: pages
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        currentIndex: backend.view === "home" ? 0
                                    : backend.view === "duplicates" ? 2
                                    : backend.view === "cleanup" ? 3
                                    : backend.view === "storage" ? 4 : 1

                        // A section arrives with a short fade rather than a cut.
                        onCurrentIndexChanged: pageFade.restart()
                        SequentialAnimation {
                            id: pageFade
                            NumberAnimation { target: pages; property: "opacity"; from: 0.35; to: 1; duration: 150; easing.type: Easing.OutCubic }
                        }

                        // Home
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            HomeView {
                                objectName: "homeView"
                                anchors.fill: parent
                            }
                        }

                        // A section
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            FilesView {
                                id: filesView
                                objectName: "filesView"
                                anchors.fill: parent
                                picked: win.picked
                                onActivate: row => backend.open(row)
                                onPick: (row, modifiers) => win.pickRow(row, modifiers)
                                onContext: row => {
                                    backend.select(row);
                                    contextMenu.row = row;
                                    contextMenu.popup();
                                }
                            }
                        }

                        // Duplicates
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            DuplicatesView {
                                anchors.fill: parent
                            }
                        }

                        // Clean Up
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            CleanupView {
                                anchors.fill: parent
                            }
                        }

                        // Storage
                        Item {
                            objectName: "storageView"
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            StorageView {
                                anchors.fill: parent
                            }
                        }
                    }
                }
            }

            Inspector {
                objectName: "inspector"
                Layout.preferredWidth: 300
                Layout.fillHeight: true
                visible: backend.inspector && backend.view === "library" && backend.fileCount > 0
            }
        }

            // A song plays in the window, not in a program of its own.
            Player {
                Layout.fillWidth: true
                Layout.preferredHeight: backend.playingPath !== "" ? 52 : 0
                visible: backend.playingPath !== ""
            }
        }
    }

    // ------------------------------------------------------------ overlays

    Popup {
        id: quickLook
        objectName: "quickLook"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(win.width - 80, 1040)
        height: Math.min(win.height - 80, 760)
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.12)
            radius: theme.radius
        }

        QuickLook {
            anchors.fill: parent
            file: backend.current
            onClose: quickLook.close()
        }
    }

    Popup {
        id: help
        objectName: "help"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(720, win.width - 80)
        padding: 24
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.12)
            radius: theme.radius
        }

        ColumnLayout {
            spacing: 14
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Text {
                text: qsTr("Shortcuts")
                font.pixelSize: 16
                font.weight: Font.DemiBold
                color: theme.foreground
                Layout.bottomMargin: 4
            }

            Repeater {
                model: [
                    { keys: "↑ ↓ ← →", action: qsTr("Move through the shelf") },
                    { keys: "Space", action: qsTr("Quick look at the file") },
                    { keys: "Return", action: qsTr("Open it") },
                    { keys: "Shift+Return", action: qsTr("Show it in its folder") },
                    { keys: "Delete", action: qsTr("Move it to the trash") },
                    { keys: "Ctrl+C / Ctrl+V", action: qsTr("Copy and paste files") },
                    { keys: "Ctrl+Shift+N", action: qsTr("New folder") },
                    { keys: "F2", action: qsTr("Rename") },
                    { keys: "Ctrl+Alt+T", action: qsTr("Open a terminal here") },
                    { keys: "/", action: qsTr("Search, as you would say it") },
                    { keys: "Ctrl+A", action: qsTr("Pick every file in the section") },
                    { keys: "G / L", action: qsTr("Grid or list") },
                    { keys: "+ / −", action: qsTr("Bigger or smaller cards") },
                    { keys: "S", action: qsTr("Change what it is sorted by") },
                    { keys: "I", action: qsTr("Show or hide the inspector") },
                    { keys: "Backspace", action: qsTr("Go back") },
                    { keys: "H", action: qsTr("Home") },
                    { keys: "1 … 6", action: qsTr("Images through Apps") },
                    { keys: "R", action: qsTr("Recents") },
                    { keys: "T", action: qsTr("Storage") },
                    { keys: "D", action: qsTr("Duplicates") },
                    { keys: "C", action: qsTr("Clean Up") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]

                delegate: RowLayout {
                    required property var modelData
                    spacing: 20

                    Text {
                        Layout.preferredWidth: 96
                        text: modelData.keys
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: theme.accent
                    }
                    Text {
                        Layout.fillWidth: true
                        text: modelData.action
                        font.pixelSize: 12
                        color: theme.foreground
                    }
                }
            }
        }
    }

    Menu {
        id: sortMenu
        Material.roundedScale: theme.radius

        Repeater {
            model: [
                { key: "date", label: qsTr("Date") },
                { key: "name", label: qsTr("Name") },
                { key: "size", label: qsTr("Size") },
                { key: "kind", label: qsTr("Kind") }
            ]

            MenuItem {
                required property var modelData
                text: modelData.label + (backend.sortKey === modelData.key ? "  ✓" : "")
                onTriggered: backend.setSort(modelData.key)
            }
        }
    }

    // Renaming asks for a name in a small dialog: one field, Enter, done.
    Dialog {
        id: renameDialog
        objectName: "renameDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: qsTr("Rename")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.hairline
            radius: theme.radius
        }
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            renameField.forceActiveFocus();
            renameField.selectAll();
        }
        onAccepted: backend.renamePath(backend.current.path || "", renameField.text)

        TextField {
            id: renameField
            objectName: "renameField"
            implicitWidth: 320
            placeholderText: qsTr("Name")
            onAccepted: renameDialog.accept()
        }
    }

    Menu {
        id: contextMenu
        property int row: -1
        Material.roundedScale: theme.radius

        MenuItem { text: qsTr("Open"); onTriggered: backend.open(contextMenu.row) }
        MenuItem { text: qsTr("Quick look"); onTriggered: quickLook.open() }
        MenuItem { text: qsTr("Show in folder"); onTriggered: backend.reveal(contextMenu.row) }
        MenuItem { text: qsTr("Rename…"); enabled: !backend.current.isApp; onTriggered: win.askRename() }
        MenuSeparator {}
        MenuItem { text: qsTr("Copy"); onTriggered: backend.copyPaths(win.pickedPaths()) }
        MenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(backend.current.path || "") }
        MenuItem { text: qsTr("Pin the folder"); onTriggered: backend.pinPath(backend.current.folder || "") }
        MenuItem {
            text: qsTr("Open in terminal")
            onTriggered: backend.openTerminal(backend.current.folder || backend.folder)
        }
        MenuSeparator {}
        MenuItem {
            text: qsTr("Compress to a .zip")
            onTriggered: backend.compressPaths(win.pickedPaths())
        }
        MenuItem {
            text: qsTr("Extract here")
            visible: backend.current.preview !== undefined && ["ZIP", "TAR", "GZ", "TGZ", "XZ", "ZST", "7Z", "RAR", "BZ2", "ISO"]
                .indexOf(backend.current.kind) >= 0
            onTriggered: backend.extractArchive(backend.current.path || "")
        }
        MenuSeparator {}
        MenuItem { text: qsTr("Paste here"); onTriggered: backend.pasteInto(backend.current.folder || backend.folder) }
        MenuItem { text: qsTr("New folder here"); onTriggered: backend.newFolder() }
        MenuSeparator {}
        MenuItem {
            text: qsTr("Put back")
            visible: backend.inTrash
            onTriggered: backend.restorePaths(win.pickedPaths())
        }
        MenuItem {
            text: qsTr("Empty the trash")
            visible: backend.inTrash
            onTriggered: backend.emptyTrash()
        }
        MenuSeparator {}
        MenuItem { text: qsTr("Move to the trash"); onTriggered: backend.trashPaths(win.pickedPaths()) }
    }

    // A short word about what just happened.
    Rectangle {
        id: toast
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        width: toastText.implicitWidth + 32
        height: 36
        radius: 18
        color: theme.colors.darker_background || Qt.darker(theme.background, 1.3)
        border.width: 1
        border.color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.14)
        visible: opacity > 0
        opacity: backend.message !== "" ? 1 : 0
        z: 10
        Behavior on opacity { NumberAnimation { duration: 140 } }

        Text {
            id: toastText
            anchors.centerIn: parent
            text: backend.message
            font.pixelSize: 12
            color: theme.foreground
        }

        Timer {
            running: backend.message !== ""
            interval: 2600
            onTriggered: backend.clearMessage()
        }
    }

    // The window itself starts with the keyboard, so single-key shortcuts
    // work at once; the search field takes it when it is asked for.
    Component.onCompleted: root.forceActiveFocus()

    // ------------------------------------------------------------ keys

    Shortcut { sequence: "?"; enabled: !win.typing; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing && !quickLook.opened; onActivated: Qt.quit() }
    Shortcut { sequence: "Space"; enabled: !win.typing && backend.fileCount > 0; onActivated: quickLook.opened ? quickLook.close() : quickLook.open() }
    Shortcut { sequence: "Return"; enabled: !win.typing && !quickLook.opened; onActivated: backend.open(backend.selectedIndex) }
    Shortcut { sequence: "Shift+Return"; enabled: !win.typing && !quickLook.opened; onActivated: backend.reveal(backend.selectedIndex) }
    Shortcut { sequence: "Delete"; enabled: !win.typing && !quickLook.opened; onActivated: backend.trashPaths(win.pickedPaths()) }
    Shortcut { sequence: "Ctrl+V"; enabled: !win.typing; onActivated: backend.pasteInto(backend.folder) }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !win.typing; onActivated: backend.newFolder() }
    Shortcut { sequence: "F2"; enabled: !win.typing && !backend.current.isApp; onActivated: win.askRename() }
    Shortcut { sequence: "Ctrl+Alt+T"; enabled: !win.typing; onActivated: backend.openTerminal(backend.current.folder || backend.folder) }
    Shortcut { sequence: "Ctrl+C"; enabled: !win.typing; onActivated: backend.copyPaths(win.pickedPaths()) }
    Shortcut { sequence: "/"; enabled: !win.typing; onActivated: win.focusSearch() }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.focusSearch() }
    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: win.picked = ({}) }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.goBack() }
    Shortcut { sequence: "H"; enabled: !win.typing; onActivated: backend.goHome() }
    Shortcut { sequence: "R"; enabled: !win.typing; onActivated: backend.setSection("recents") }
    Shortcut { sequence: "T"; enabled: !win.typing; onActivated: backend.setSection("storage") }
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: backend.setSection("images") }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: backend.setSection("videos") }
    Shortcut { sequence: "3"; enabled: !win.typing; onActivated: backend.setSection("music") }
    Shortcut { sequence: "4"; enabled: !win.typing; onActivated: backend.setSection("documents") }
    Shortcut { sequence: "5"; enabled: !win.typing; onActivated: backend.setSection("archives") }
    Shortcut { sequence: "6"; enabled: !win.typing; onActivated: backend.setSection("apps") }
    Shortcut { sequence: "D"; enabled: !win.typing; onActivated: backend.setSection("duplicates") }
    Shortcut { sequence: "C"; enabled: !win.typing; onActivated: backend.setSection("cleanup") }
    Shortcut { sequence: "G"; enabled: !win.typing; onActivated: backend.setLayout("grid") }
    Shortcut { sequence: "L"; enabled: !win.typing; onActivated: backend.setLayout("list") }
    Shortcut { sequence: "I"; enabled: !win.typing; onActivated: backend.toggleInspector() }
    Shortcut { sequence: "S"; enabled: !win.typing; onActivated: backend.cycleSort() }
    Shortcut { sequence: "+"; enabled: !win.typing; onActivated: backend.zoom(40) }
    Shortcut { sequence: "-"; enabled: !win.typing; onActivated: backend.zoom(-40) }
    Shortcut {
        sequences: [StandardKey.SelectAll]
        enabled: !win.typing
        onActivated: {
            let all = {};
            for (let i = 0; i < backend.fileCount; ++i)
                all[backend.pathAt(i)] = true;
            win.picked = all;
        }
    }
    Shortcut {
        sequence: "Left"
        enabled: quickLook.opened
        onActivated: backend.selectNext(-1)
    }
    Shortcut {
        sequence: "Right"
        enabled: quickLook.opened
        onActivated: backend.selectNext(1)
    }
}
