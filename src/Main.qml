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
    width: 1080
    height: 700
    minimumWidth: 640
    minimumHeight: 460
    visible: true
    title: "Hylla"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color muted: Style.secondary
    // Files picked out one at a time with Ctrl, or a run of them with Shift.
    property var picked: ({})
    readonly property bool typing: searchField.activeFocus || win.renameRow >= 0
    readonly property int selectedCount: Object.keys(picked).length
    // Inline rename, and the picture that follows the pointer while dragging.
    property int renameRow: -1
    property bool dragActive: false
    property var dragPaths: []
    property string dragLabel: ""
    property string dragDetail: ""
    property string dragIcon: "documents"
    // The folder or sidebar target the drag is currently over.
    property string dropTargetPath: ""
    property Item dragGhostItem: dragGhost
    // The suggestions stay while the search is being written, whether or not
    // the field has the keyboard at that instant.
    property bool searchOpen: false

    // Sentences the search understands, shown while the field is empty. They
    // are translated, because the search reads Norwegian too.
    readonly property var searchSuggestions: [
        qsTr("pdfs from last week"),
        qsTr("screenshots over 2 mb"),
        qsTr("files over 1 gb"),
        qsTr("writing apps"),
        qsTr("from github"),
        qsTr("bilder fra i fjor")
    ]

    function pathIsPicked(path) {
        return win.picked[path] === true;
    }

    function pickRow(row, modifiers) {
        win.closeSearch();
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

    // The menu that fits what was right-clicked, with no rows that don't.
    function openContextMenu(row) {
        backend.select(row);
        if (backend.inTrash) {
            trashMenu.row = row;
            trashMenu.popup();
        } else if (backend.current.isApp === true) {
            appMenu.row = row;
            appMenu.popup();
        } else {
            fileMenu.row = row;
            fileMenu.popup();
        }
    }

    // The drag picture: set up where the card is, then follow the pointer
    // while tracking the drop target underneath.
    function beginDrag(label, detail, icon, item, paths) {
        dragPaths = paths || [];
        backend.setDragPaths(dragPaths);
        dragLabel = label;
        dragDetail = detail;
        dragIcon = icon;
        const at = item.mapToItem(null, 0, 0);
        dragGhostItem.x = at.x + 16;
        dragGhostItem.y = at.y + 14;
    }

    function endDrag() {
        dragActive = false;
        dropTargetPath = "";
        dragPaths = [];
    }

    // Commits an internal drag onto whichever drop target is lit up under the
    // pointer (folder card/row, sidebar favorite, Favorites zone, Trash,
    // Downloads, breadcrumb, volume, or column). Hold Ctrl to copy instead of move.
    function finishDrag(modifiers) {
        const wasDragging = dragActive;
        const target = dropTargetPath;
        const sources = dragPaths.slice();
        endDrag();
        backend.setDragPaths([]);
        if (!wasDragging || target === "" || sources.length === 0)
            return;
        if (target === ":favorites") {
            backend.pinDropped(sources);
        } else if (target === ":trash") {
            backend.trashPaths(sources);
        } else if (target.indexOf("/") === 0) {
            if (modifiers & Qt.ControlModifier)
                backend.copyPathsTo(sources, target);
            else
                backend.movePaths(sources, target);
        }
    }

    function askRename() {
        if (backend.current.isApp === true || backend.fileCount === 0)
            return;
        renameRow = backend.selectedIndex;
    }

    function focusSearch() {
        searchOpen = true;
        searchField.forceActiveFocus();
        searchField.selectAll();
    }

    // Out of the search: no focus kept, nothing waiting for a key press, and
    // the keyboard back in the window so it moves when you change window.
    function closeSearch() {
        if (!searchOpen && !searchField.activeFocus)
            return;
        searchOpen = false;
        searchField.focus = false;
        root.forceActiveFocus();
    }

    Connections {
        target: backend
        function onViewChanged() {
            win.picked = ({});
            win.searchOpen = false;
            win.renameRow = -1;
        }
    }

    // The card can't follow the pointer — the grid owns where it is — so this
    // is what the pointer carries, in the window's own coordinates.
    Rectangle {
        id: dragGhost
        objectName: "dragGhost"
        visible: win.dragActive
        z: 1000
        width: Math.min(268, dragText.implicitWidth + 74)
        height: 46
        radius: Style.controlRadius
        color: theme.background
        border.width: 1.5
        border.color: win.dropTargetPath === ":trash" ? Style.danger : theme.accent
        opacity: 0.96

        RowLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                radius: Style.smallRadius
                color: win.dropTargetPath === ":trash" ? Style.dangerSoft : Style.accentSoft

                Glyph {
                    anchors.centerIn: parent
                    name: win.dropTargetPath === ":trash" ? "trash" : win.dragIcon
                    size: 16
                    color: win.dropTargetPath === ":trash" ? Style.danger : theme.accent
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    id: dragText
                    Layout.fillWidth: true
                    text: win.dragLabel
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideMiddle
                }
                Text {
                    Layout.fillWidth: true
                    text: win.dropTargetPath === ":favorites" ? qsTr("Pin to Favorites")
                        : win.dropTargetPath === ":trash" ? qsTr("Move to the trash")
                        : win.dropTargetPath !== "" ? qsTr("Move to %1").arg(backend.fileName(win.dropTargetPath) || win.dropTargetPath)
                        : win.dragDetail
                    font.pixelSize: 9
                    color: win.dropTargetPath !== "" ? (win.dropTargetPath === ":trash" ? Style.danger : theme.accent) : Style.muted
                    elide: Text.ElideRight
                }
            }
        }
    }

    // A click on anything that isn't a control leaves the search, so the
    // field never sits waiting for keys you meant for somewhere else.
    MouseArea {
        anchors.fill: parent
        z: -1
        onClicked: win.closeSearch()
    }

    onActiveChanged: {
        if (!win.active) {
            win.closeSearch();
            if (win.dragActive) {
                win.endDrag();
                backend.setDragPaths([]);
            }
        } else if (!win.typing) {
            root.forceActiveFocus();
        }
    }

    RowLayout {
        id: root
        anchors.fill: parent
        spacing: 0
        focus: true
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        Sidebar {
            Layout.preferredWidth: 236
            Layout.fillHeight: true
            onChosen: section => {
                win.closeSearch();
                backend.setSection(section);
            }
        }

        // Everything above the section: unified macOS-style toolbar and views.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 56

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: 18
            spacing: 10

            // Back / Forward navigation pair, Finder-style.
            Row {
                spacing: 2
                visible: backend.canGoBack || backend.canGoForward || backend.view !== "home"

                Rectangle {
                    width: 28
                    height: 28
                    radius: Style.smallRadius
                    color: hoverBack.hovered && (backend.canGoBack || backend.view !== "home") ? Style.hover : "transparent"
                    opacity: backend.canGoBack || backend.view !== "home" ? 1 : 0.35
                    Glyph {
                        anchors.centerIn: parent
                        name: "back"
                        size: 16
                        color: theme.foreground
                    }
                    HoverHandler { id: hoverBack }
                    MouseArea {
                        anchors.fill: parent
                        enabled: backend.canGoBack || backend.view !== "home"
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.goBack()
                    }
                }

                Rectangle {
                    width: 28
                    height: 28
                    radius: Style.smallRadius
                    visible: backend.section === "folder" || backend.canGoForward
                    color: hoverForward.hovered && backend.canGoForward ? Style.hover : "transparent"
                    opacity: backend.canGoForward ? 1 : 0.32
                    Glyph {
                        anchors.centerIn: parent
                        name: "forward"
                        size: 16
                        color: theme.foreground
                    }
                    HoverHandler { id: hoverForward }
                    MouseArea {
                        anchors.fill: parent
                        enabled: backend.canGoForward
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.goForward()
                    }
                }
            }

            ColumnLayout {
                id: heading
                spacing: 1
                Layout.preferredWidth: Math.min(Math.max(heading.implicitWidth, 110), win.width * 0.34)
                Layout.maximumWidth: 440

                Text {
                    Layout.fillWidth: true
                    text: backend.title !== "" ? backend.title : qsTr("Home")
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    text: win.selectedCount > 1
                          ? qsTr("%n selected", "", win.selectedCount) + " · " + backend.sizeForPaths(Object.keys(win.picked))
                          : backend.subtitle
                    font.pixelSize: 11
                    color: win.selectedCount > 1 ? theme.accent : win.muted
                    elide: Text.ElideMiddle
                    visible: text !== ""
                }
            }

            Item { Layout.fillWidth: true }

            // Unified search pill.
            Rectangle {
                id: searchBox
                Layout.preferredWidth: Math.max(150, Math.min(340, win.width * 0.27))
                Layout.preferredHeight: 32
                radius: Style.controlRadius
                color: searchField.activeFocus ? Style.selection
                     : hoverSearch.hovered ? Style.controlHover : Style.control
                border.width: 1
                border.color: searchField.activeFocus ? theme.accent : Style.border
                Behavior on border.color { ColorAnimation { duration: 120 } }
                Behavior on color { ColorAnimation { duration: 110 } }

                Glyph {
                    id: searchGlyph
                    name: "search"
                    size: 14
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    color: searchField.activeFocus ? theme.accent : win.muted
                }

                TextField {
                    id: searchField
                    objectName: "searchField"
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 7
                    anchors.right: sparkleGlyph.left
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.foreground
                    font.pixelSize: 12
                    background: Item {}
                    padding: 0
                    selectByMouse: true
                    onTextEdited: backend.setQuery(text)
                    onAccepted: backend.setQuery(text)
                    Keys.onEscapePressed: {
                        backend.clearQuery();
                        win.searchOpen = false;
                    }
                    Connections {
                        target: backend
                        function onQueryChanged() {
                            if (searchField.text !== backend.query)
                                searchField.text = backend.query;
                        }
                    }
                }

                Text {
                    anchors.left: searchGlyph.right
                    anchors.leftMargin: 7
                    anchors.right: clearGlyph.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Search files and folders")
                    font.pixelSize: 12
                    color: win.muted
                    elide: Text.ElideRight
                    visible: searchField.text === "" && !searchField.activeFocus
                }

                // Subtle keycap hint when empty and unfocused.
                Rectangle {
                    anchors.right: sparkleGlyph.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    radius: 4
                    visible: searchField.text === "" && !searchField.activeFocus
                    color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.06)
                    border.width: 1
                    border.color: Style.hairline

                    Text {
                        anchors.centerIn: parent
                        text: "/"
                        font.pixelSize: 10
                        font.weight: Font.Medium
                        color: Style.muted
                    }
                }

                Glyph {
                    id: sparkleGlyph
                    name: "sparkle"
                    size: 13
                    anchors.right: clearGlyph.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    color: assistant.enabled ? theme.accent : win.muted
                    opacity: assistant.enabled ? 1 : 0.55
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (assistant.enabled && backend.query !== "")
                                assistant.interpret(backend.query);
                            else
                                smartSearchDialog.open();
                        }
                    }
                }

                Glyph {
                    id: clearGlyph
                    name: "close"
                    size: 13
                    anchors.right: parent.right
                    anchors.rightMargin: 9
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

            // Segmented view control: Grid, List, Columns.
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: 102
                radius: Style.controlRadius
                color: Style.control
                border.width: 1
                border.color: Style.border

                Row {
                    anchors.centerIn: parent
                    spacing: 2

                    Repeater {
                        model: [
                            { key: "grid", icon: "grid", tip: qsTr("Grid") + " (Ctrl+1)" },
                            { key: "list", icon: "list", tip: qsTr("List") + " (Ctrl+2)" },
                            { key: "columns", icon: "columns", tip: qsTr("Columns") + " (Ctrl+3)" }
                        ]

                        delegate: Rectangle {
                            id: seg
                            required property var modelData
                            width: 30
                            height: 26
                            radius: Style.smallRadius
                            color: backend.layout === modelData.key ? Style.selection
                                 : segHover.hovered ? Style.hover : "transparent"
                            Behavior on color { ColorAnimation { duration: 100 } }

                            Glyph {
                                anchors.centerIn: parent
                                name: modelData.icon
                                size: 14
                                color: backend.layout === modelData.key ? theme.accent : win.muted
                            }
                            ToolTip.visible: segHover.hovered
                            ToolTip.text: modelData.tip
                            ToolTip.delay: 500
                            HoverHandler { id: segHover }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.setLayout(modelData.key)
                            }
                        }
                    }
                }
            }

            // Sort dropdown button.
            Rectangle {
                id: sortButton
                Layout.preferredHeight: 32
                Layout.preferredWidth: win.width < 1060 ? 32 : sortLabel.implicitWidth + 40
                radius: Style.controlRadius
                color: hoverSort.hovered ? Style.controlHover : Style.control
                border.width: 1
                border.color: Style.border
                Behavior on color { ColorAnimation { duration: 100 } }

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Glyph {
                        name: "sort"
                        size: 14
                        anchors.verticalCenter: parent.verticalCenter
                        color: win.muted
                    }
                    Text {
                        id: sortLabel
                        anchors.verticalCenter: parent.verticalCenter
                        visible: win.width >= 1060
                        text: backend.sortLabel
                        font.pixelSize: 11
                        font.weight: Font.Medium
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

            // Inspector toggle button.
            Rectangle {
                Layout.preferredHeight: 32
                Layout.preferredWidth: 32
                radius: Style.controlRadius
                color: backend.inspector ? Style.selection
                     : hoverInspector.hovered ? Style.controlHover : Style.control
                border.width: 1
                border.color: backend.inspector ? Style.accentHairline : Style.border
                Behavior on color { ColorAnimation { duration: 100 } }

                Glyph {
                    anchors.centerIn: parent
                    name: "info"
                    size: 15
                    color: backend.inspector ? theme.accent : win.muted
                }
                HoverHandler { id: hoverInspector }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.toggleInspector()
                }
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Style.hairline
        }
        }

        // With the field empty, a few ways to ask for something: real
        // sentences this search understands, so nobody has to guess.
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: win.searchOpen && searchField.text === "" && backend.query === "" ? 10 : 0
            Layout.preferredHeight: win.searchOpen && searchField.text === "" && backend.query === "" ? 32 : 0
            spacing: 6
            visible: Layout.preferredHeight > 0

            Repeater {
                model: searchSuggestions

                delegate: Rectangle {
                    required property string modelData
                    height: 24
                    width: suggestionText.implicitWidth + 20
                    radius: Style.chipRadius
                    color: suggestionHover.containsMouse ? Style.hover : "transparent"
                    border.width: 1
                    border.color: Style.hairline

                    Text {
                        id: suggestionText
                        anchors.centerIn: parent
                        text: modelData
                        font.pixelSize: 10 < 11 ? 11 : 11
                        color: Style.secondary
                    }
                    MouseArea {
                        id: suggestionHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setQuery(modelData)
                    }
                }
            }
        }

        // In a folder, the search either stays in it or goes through
        // everything; the switch says which and is always in sight.
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: backend.section === "folder" ? 8 : 0
            Layout.preferredHeight: backend.section === "folder" ? 28 : 0
            spacing: 6
            visible: backend.section === "folder"

            Repeater {
                model: [
                    { everywhere: false, label: qsTr("This folder") },
                    { everywhere: true, label: qsTr("Everywhere") }
                ]

                delegate: Rectangle {
                    required property var modelData
                    height: 24
                    width: scopeText.implicitWidth + 20
                    radius: Style.chipRadius
                    color: backend.searchEverywhere === modelData.everywhere
                           ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.20) : "transparent"
                    border.width: 1
                    border.color: backend.searchEverywhere === modelData.everywhere
                                  ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45) : Style.hairline

                    Text {
                        id: scopeText
                        anchors.centerIn: parent
                        text: modelData.label
                        font.pixelSize: 10
                        color: backend.searchEverywhere === modelData.everywhere ? theme.foreground : Style.secondary
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.setSearchEverywhere(modelData.everywhere)
                    }
                }
            }
        }

        // What the search understood, as chips you can take back out.
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: backend.chips.length > 0 ? 8 : 0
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
                    color: chip.modelData.kind === "not" ? "transparent"
                         : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                    border.width: 1
                    border.color: chip.modelData.kind === "not" ? Style.secondary
                                : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.4)
                    // An exclusion is drawn as one, not only coloured as one.
                    Rectangle {
                        visible: chip.modelData.kind === "not"
                        anchors.fill: parent
                        anchors.margins: 2
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: Style.secondary
                        opacity: 0.35
                    }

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
                                onClicked: {
                                    backend.removeChip(chip.index);
                                    searchField.forceActiveFocus();
                                }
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
                                    : backend.view === "storage" ? 4
                                    : backend.view === "computer" ? 5 : 1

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

                            // Columns view works in both folders and shelves/search.
                            MillerView {
                                id: millerView
                                objectName: "millerView"
                                anchors.fill: parent
                                visible: backend.layout === "columns"
                                onBackgroundContext: backgroundMenu.popup()
                            }

                            FilesView {
                                id: filesView
                                objectName: "filesView"
                                anchors.fill: parent
                                visible: backend.layout !== "columns"
                                picked: win.picked
                                onActivate: row => backend.open(row)
                                onPick: (row, modifiers) => win.pickRow(row, modifiers)
                                onContext: row => win.openContextMenu(row)
                                onBackgroundContext: backgroundMenu.popup()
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
                                id: storageView
                                anchors.fill: parent
                                picked: win.picked
                                onActivate: row => backend.open(row)
                                onPick: (row, modifiers) => win.pickRow(row, modifiers)
                                onContext: row => win.openContextMenu(row)
                            }
                        }

                        // Computer
                        Item {
                            objectName: "computerView"
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            ComputerView {
                                anchors.fill: parent
                                onContext: place => {
                                    placeMenu.place = place;
                                    placeMenu.popup();
                                }
                            }
                        }
                    }
                }
            }

            Inspector {
                objectName: "inspector"
                Layout.preferredWidth: 296
                Layout.fillHeight: true
                visible: backend.inspector && backend.view === "library" && backend.fileCount > 0 && win.width >= 820
                onQuickLookAsked: quickLook.open()
            }
        }

            // macOS Finder-style bottom Path Bar + Status Bar: clickable folder
            // trail (with drop support) on the left, live item/disk summary on
            // the right.
            Rectangle {
                id: statusBar
                Layout.fillWidth: true
                Layout.preferredHeight: backend.view === "library" ? 30 : 0
                visible: backend.view === "library"
                color: Style.sunken

                readonly property string activePath: backend.section === "folder" && backend.folder !== ""
                    ? backend.folder
                    : ((backend.current && backend.current.folder) ? String(backend.current.folder) : "")
                readonly property var pathParts: activePath !== ""
                    ? activePath.split("/").filter(function (part) { return part !== ""; })
                    : []

                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Style.hairline
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 16
                    spacing: 8

                    Row {
                        id: pathTrail
                        spacing: 2
                        visible: statusBar.pathParts.length > 0

                        Repeater {
                            model: statusBar.pathParts

                            delegate: Item {
                                id: pCrumb
                                required property int index
                                required property string modelData

                                readonly property string dropPath: {
                                    let out = "";
                                    for (let i = 0; i <= pCrumb.index; ++i)
                                        out += "/" + statusBar.pathParts[i];
                                    return out;
                                }
                                readonly property bool isDrop: win.dropTargetPath === pCrumb.dropPath || pDrop.containsDrag

                                width: pRow.implicitWidth + 10
                                height: 22
                                anchors.verticalCenter: parent.verticalCenter

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 5
                                    color: pCrumb.isDrop ? Style.dropFill
                                         : pHover.hovered ? Style.hover : "transparent"
                                    border.width: pCrumb.isDrop ? 1 : 0
                                    border.color: theme.accent
                                }

                                Row {
                                    id: pRow
                                    anchors.centerIn: parent
                                    spacing: 4

                                    Glyph {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: pCrumb.index === 0 ? "disk" : "folder"
                                        size: 11
                                        color: pCrumb.isDrop ? theme.accent : Style.muted
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: pCrumb.modelData
                                        font.pixelSize: 11
                                        font.weight: pCrumb.index === statusBar.pathParts.length - 1 ? Font.Medium : Font.Normal
                                        color: pCrumb.isDrop || pHover.hovered ? theme.accent
                                             : pCrumb.index === statusBar.pathParts.length - 1 ? theme.foreground : Style.secondary
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: pCrumb.index < statusBar.pathParts.length - 1
                                        text: "›"
                                        font.pixelSize: 11
                                        color: Style.muted
                                        opacity: 0.6
                                    }
                                }

                                HoverHandler { id: pHover }
                                DropArea {
                                    id: pDrop
                                    anchors.fill: parent
                                    onEntered: drag => {
                                        drag.accept(Qt.MoveAction);
                                        win.dropTargetPath = pCrumb.dropPath;
                                    }
                                    onExited: if (win.dropTargetPath === pCrumb.dropPath)
                                        win.dropTargetPath = "";
                                    onDropped: drop => {
                                        const sources = backend.dropSources(drop.urls);
                                        if (sources.length > 0)
                                            backend.movePaths(sources, pCrumb.dropPath);
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.navigate(pCrumb.dropPath)
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: win.selectedCount > 1
                              ? qsTr("%n selected", "", win.selectedCount) + " · " + backend.sizeForPaths(Object.keys(win.picked))
                              : qsTr("%n items", "", backend.fileCount) + " · " + backend.sizeText(backend.diskFree) + " " + qsTr("free")
                        font.pixelSize: 10
                        font.weight: win.selectedCount > 1 ? Font.DemiBold : Font.Normal
                        color: win.selectedCount > 1 ? theme.accent : Style.muted
                    }
                }
            }

            // A copy or a move of any size says how far it has come, and can
            // be stopped.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: backend.taskRunning ? 40 : 0
                visible: backend.taskRunning
                color: Style.panel

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 16
                    spacing: 12

                    Text {
                        text: backend.taskLabel
                        font.pixelSize: 11
                        color: theme.foreground
                        Layout.preferredWidth: 180
                        elide: Text.ElideRight
                    }

                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6

                        Rectangle {
                            anchors.fill: parent
                            radius: 3
                            color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.12)
                        }
                        Rectangle {
                            height: parent.height
                            radius: 3
                            width: Math.max(2, parent.width * backend.taskProgress / 100)
                            color: theme.accent
                            Behavior on width { NumberAnimation { duration: 140 } }
                        }
                    }

                    Text {
                        text: backend.taskProgress + "%"
                        font.pixelSize: 11
                        color: Style.secondary
                        Layout.preferredWidth: 40
                        horizontalAlignment: Text.AlignRight
                    }

                    Text {
                        text: qsTr("Stop")
                        font.pixelSize: 11
                        color: theme.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.cancelTask()
                        }
                    }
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
            border.color: Style.border
            radius: Style.radius
        }

        QuickLook {
            anchors.fill: parent
            file: backend.current
            onClose: quickLook.close()
        }
    }

    Popup {
        id: welcomePopup
        objectName: "welcome"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        padding: 0
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape
        visible: backend.welcome
        background: Rectangle { color: Qt.rgba(0, 0, 0, 0.55) }

        WelcomeView {
            anchors.fill: parent
            onStart: backend.dismissWelcome()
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
            border.color: Style.border
            radius: Style.radius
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

            // The welcome is worth seeing twice, if only to show someone else.
            Text {
                text: qsTr("Show the welcome again")
                font.pixelSize: 11
                color: theme.accent
                Layout.topMargin: 4
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -6
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        help.close();
                        backend.showWelcome();
                    }
                }
            }

            Repeater {
                model: [
                    { keys: "↑ ↓ ← →", action: qsTr("Move through the shelf") },
                    { keys: "Space", action: qsTr("Quick look at the file") },
                    { keys: "Return", action: qsTr("Open it") },
                    { keys: "Shift+Return", action: qsTr("Show it in its folder") },
                    { keys: "Delete", action: qsTr("Move it to the trash") },
                    { keys: "Ctrl+C / Ctrl+X", action: qsTr("Copy or cut what is picked") },
                    { keys: "Ctrl+V", action: qsTr("Paste into this folder") },
                    { keys: "Ctrl+Z", action: qsTr("Undo the last thing done to a file") },
                    { keys: "F5", action: qsTr("Read the folder again") },
                    { keys: "Ctrl+Shift+N", action: qsTr("New folder") },
                    { keys: "F2", action: qsTr("Rename") },
                    { keys: "Shift+F10", action: qsTr("The menu for the selection") },
                    { keys: "Ctrl+Alt+T", action: qsTr("Open a terminal here") },
                    { keys: "Ctrl+D", action: qsTr("Save this search") },
                    { keys: "Ctrl+,", action: qsTr("Smart search settings") },
                    { keys: "/", action: qsTr("Search, as you would say it") },
                    { keys: "Ctrl+A", action: qsTr("Pick every file in the section") },
                    { keys: "G / L", action: qsTr("Grid or list") },
                    { keys: "V", action: qsTr("Next view: grid, list, columns") },
                    { keys: "+ / −", action: qsTr("Bigger or smaller cards") },
                    { keys: "S", action: qsTr("Change what it is sorted by") },
                    { keys: "I", action: qsTr("Show or hide the inspector") },
                    { keys: "Backspace", action: qsTr("Go back") },
                    { keys: "Alt+Up", action: qsTr("The folder above") },
                    { keys: "Ctrl+Right", action: qsTr("Forward again") },
                    { keys: "H", action: qsTr("Home") },
                    { keys: "1 … 6", action: qsTr("Images through Apps") },
                    { keys: "R", action: qsTr("Recents") },
                    { keys: "T", action: qsTr("Storage") },
                    { keys: "Ctrl+E", action: qsTr("Computer: every volume and folder") },
                    { keys: "Ctrl+H", action: qsTr("Show hidden files") },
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

    // Which program should open this, when the default one is the wrong one.
    Dialog {
        id: openWithDialog
        objectName: "openWithDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        width: Math.min(480, win.width - 80)
        height: Math.min(460, win.height - 80)
        modal: true
        title: qsTr("Open with")
        Material.roundedScale: theme.radius
        padding: 0
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Style.radius
        }

        onOpened: {
            openWithField.text = "";
            openWithList.filter = "";
            openWithField.forceActiveFocus();
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            TextField {
                id: openWithField
                Layout.fillWidth: true
                placeholderText: qsTr("Search for a program")
                onTextEdited: openWithList.filter = text.toLowerCase()
            }

            ListView {
                id: openWithList
                property string filter: ""
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 2
                model: filter === ""
                       ? backend.appsForOpening()
                       : backend.appsForOpening().filter(function (app) {
                             return app.name.toLowerCase().indexOf(filter) >= 0;
                         })

                delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    width: openWithList.width
                    height: 40
                    radius: Math.min(6, theme.radius)
                    color: appPointer.containsMouse ? Style.hover : "transparent"

                    Image {
                        id: appIcon
                        source: appRow.modelData.icon
                        sourceSize.width: 40
                        sourceSize.height: 40
                        width: 22
                        height: 22
                        anchors.left: parent.left
                        anchors.leftMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                    Text {
                        anchors.left: appIcon.right
                        anchors.leftMargin: 10
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: appRow.modelData.name
                        font.pixelSize: 12
                        color: theme.foreground
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: appPointer
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.openWith(appRow.modelData.path, backend.current.path || "");
                            openWithDialog.close();
                        }
                    }
                }
            }
        }
    }

    // A search worth keeping gets a name, and a place in the sidebar.
    Dialog {
        id: saveSearchDialog
        objectName: "saveSearchDialog"
        parent: Overlay.overlay
        anchors.centerIn: parent
        modal: true
        title: qsTr("Save this search")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Style.radius
        }
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            searchNameField.text = backend.query;
            searchNameField.forceActiveFocus();
            searchNameField.selectAll();
        }
        onAccepted: backend.saveSearch(searchNameField.text)

        TextField {
            id: searchNameField
            objectName: "searchNameField"
            implicitWidth: 320
            placeholderText: qsTr("Name")
            onAccepted: saveSearchDialog.accept()
        }
    }

    AppMenu {
        id: sortMenu
        objectName: "sortMenu"

        AppMenuItem {
            text: qsTr("Date")
            checkable: true
            checked: backend.sortKey === "date"
            onTriggered: backend.setSort("date")
        }
        AppMenuItem {
            text: qsTr("Name")
            checkable: true
            checked: backend.sortKey === "name"
            onTriggered: backend.setSort("name")
        }
        AppMenuItem {
            text: qsTr("Size")
            checkable: true
            checked: backend.sortKey === "size"
            onTriggered: backend.setSort("size")
        }
        AppMenuItem {
            text: qsTr("Kind")
            checkable: true
            checked: backend.sortKey === "kind"
            onTriggered: backend.setSort("kind")
        }
        AppMenuSeparator {}
        AppMenuItem {
            text: qsTr("Newest first")
            checkable: true
            checked: backend.sortDescending
            onTriggered: backend.setSortDescending(true)
        }
        AppMenuItem {
            text: qsTr("Oldest first")
            checkable: true
            checked: !backend.sortDescending
            onTriggered: backend.setSortDescending(false)
        }
    }

    // Three menus, because a menu of items that don't apply leaves holes.
    AppMenu {
        id: fileMenu
        objectName: "fileMenu"
        property int row: -1

        AppMenuItem { text: qsTr("Open"); onTriggered: backend.open(fileMenu.row) }
        AppMenuItem { text: qsTr("Quick look"); onTriggered: quickLook.open() }
        AppMenuItem { text: qsTr("Open with…"); onTriggered: openWithDialog.open() }
        AppMenuItem { text: qsTr("Show in folder"); onTriggered: backend.reveal(fileMenu.row) }
        AppMenuItem { text: qsTr("Open in Files"); onTriggered: backend.revealInFileManager(fileMenu.row) }
        AppMenuItem { text: qsTr("Open in terminal"); onTriggered: backend.openTerminal(backend.current.folder || backend.folder) }
        AppMenuSeparator {}
        AppMenuItem {
            text: qsTr("Extract here")
            visible: ["ZIP", "TAR", "GZ", "TGZ", "XZ", "ZST", "7Z", "RAR", "BZ2", "ISO"].indexOf(backend.current.kind) >= 0
            height: visible ? implicitHeight : 0
            onTriggered: backend.extractArchive(backend.current.path || "")
        }
        AppMenuItem { text: qsTr("Compress to a .zip"); onTriggered: backend.compressPaths(win.pickedPaths()) }
        AppMenuItem {
            text: qsTr("Calculate size")
            visible: backend.current.isDir === true
            height: visible ? implicitHeight : 0
            onTriggered: backend.calculateSize(backend.current.path || "")
        }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Rename…"); onTriggered: win.askRename() }
        AppMenuItem { text: qsTr("Copy"); onTriggered: backend.copyPaths(win.pickedPaths()) }
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(backend.current.path || "") }
        AppMenuItem { text: qsTr("Pin the folder"); onTriggered: backend.pinPath(backend.current.folder || "") }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Paste here"); onTriggered: backend.pasteInto(backend.current.folder || backend.folder) }
        AppMenuItem { text: qsTr("New folder here"); onTriggered: backend.newFolder() }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Move to the trash"); onTriggered: backend.trashPaths(win.pickedPaths()) }
    }

    AppMenu {
        id: appMenu
        objectName: "appMenu"
        property int row: -1

        AppMenuItem { text: qsTr("Open"); onTriggered: backend.open(appMenu.row) }
        AppMenuItem { text: qsTr("Show in folder"); onTriggered: backend.reveal(appMenu.row) }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(backend.current.path || "") }
        AppMenuItem { text: qsTr("Pin the folder"); onTriggered: backend.pinPath(backend.current.folder || "") }
    }

    // The folder itself, not a file in it.
    AppMenu {
        id: backgroundMenu

        AppMenuItem { text: qsTr("New folder here"); onTriggered: backend.newFolder() }
        AppMenuItem { text: qsTr("Paste here"); onTriggered: backend.pasteInto(backend.folder) }
        AppMenuItem { text: qsTr("Open in terminal"); onTriggered: backend.openTerminal(backend.folder) }
        AppMenuItem { text: qsTr("Pin this folder"); onTriggered: backend.addFavorite() }
        AppMenuSeparator {}
        AppMenuItem {
            text: qsTr("Show hidden files")
            checkable: true
            checked: backend.showHidden
            onTriggered: backend.setShowHidden(!backend.showHidden)
        }
        AppMenuItem {
            text: qsTr("Sort by name")
            onTriggered: backend.setSort("name")
        }
    }

    // A volume, from Computer.
    AppMenu {
        id: placeMenu
        property var place: ({})

        AppMenuItem { text: qsTr("Open"); onTriggered: backend.navigate(placeMenu.place.path) }
        AppMenuItem { text: qsTr("Open in terminal"); onTriggered: backend.openTerminal(placeMenu.place.path) }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(placeMenu.place.path || "") }
        AppMenuItem {
            text: qsTr("Show hidden files")
            checkable: true
            checked: backend.showHidden
            onTriggered: backend.setShowHidden(!backend.showHidden)
        }
    }

    AppMenu {
        id: trashMenu
        objectName: "trashMenu"
        property int row: -1

        AppMenuItem { text: qsTr("Put back"); onTriggered: backend.restorePaths(win.pickedPaths()) }
        AppMenuItem { text: qsTr("Empty the trash"); onTriggered: backend.emptyTrash() }
        AppMenuSeparator {}
        AppMenuItem { text: qsTr("Copy path"); onTriggered: backend.copyPath(backend.current.path || "") }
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

    // The model is asked only when the grammar found nothing, and only if it
    // has been turned on. Its answer still goes through this app's own filter.
    Timer {
        id: assistantDebounce
        interval: 800
        onTriggered: if (assistant.enabled && backend.query.length > 2 && !assistant.busy) assistant.interpret(backend.query)
    }

    Connections {
        target: backend
        function onQueryChanged() {
            if (assistant.enabled && backend.query.length > 2 && backend.fileCount === 0)
                assistantDebounce.restart();
            else
                assistantDebounce.stop();
        }
    }

    Connections {
        target: assistant
        function onUnderstood(filter, explanation) { backend.applyAssistantFilter(filter, explanation); }
        function onFailed(message) { backend.showMessage(message); }
    }

    // One place to say which model reads a sentence, and what it is given.
    Dialog {
        id: smartSearchDialog
        objectName: "smartSearchDialog"
        parent: Overlay.overlay
        anchors.centerIn: Overlay.overlay
        width: 460
        modal: true
        title: qsTr("Smart search")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.background
            border.width: 1
            border.color: Style.border
            radius: Style.radius
        }

        property string provider: assistant.provider
        property string model: assistant.model
        property string endpoint: assistant.endpoint
        property bool showKey: false

        onOpened: {
            provider = assistant.provider;
            model = assistant.model;
            endpoint = assistant.endpoint;
            keyField.text = "";
            keyField.placeholderText = assistant.hasApiKey ? qsTr("A key is saved") : qsTr("Paste the key");
            showKey = provider === "openrouter";
        }

        ColumnLayout {
            spacing: 12
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Text {
                Layout.fillWidth: true
                text: qsTr("The search grammar reads most sentences on its own. A model can read the rest — it is given the words you type and nothing else: no file names, no paths, no text from any file.")
                wrapMode: Text.Wrap
                font.pixelSize: 11
                color: Style.secondary
            }

            RowLayout {
                spacing: 10
                Text {
                    text: qsTr("Reads with")
                    font.pixelSize: 12
                    color: theme.foreground
                    Layout.preferredWidth: 90
                }
                ComboBox {
                    id: providerBox
                    Layout.fillWidth: true
                    model: [
                        { key: "off", label: qsTr("This app's grammar only") },
                        { key: "openrouter", label: "OpenRouter" },
                        { key: "local", label: qsTr("A model on this machine") }
                    ]
                    textRole: "label"
                    currentIndex: {
                        for (let i = 0; i < model.length; ++i)
                            if (model[i].key === smartSearchDialog.provider)
                                return i;
                        return 0;
                    }
                    onActivated: {
                        smartSearchDialog.provider = model[currentIndex].key;
                        smartSearchDialog.showKey = model[currentIndex].key === "openrouter";
                    }
                }
            }

            RowLayout {
                spacing: 10
                visible: smartSearchDialog.provider !== "off"
                Text {
                    text: qsTr("Model")
                    font.pixelSize: 12
                    color: theme.foreground
                    Layout.preferredWidth: 90
                }
                TextField {
                    Layout.fillWidth: true
                    text: smartSearchDialog.model
                    placeholderText: smartSearchDialog.provider === "local" ? "llama3.1" : "openai/gpt-4o-mini"
                    onTextEdited: smartSearchDialog.model = text
                }
            }

            RowLayout {
                spacing: 10
                visible: smartSearchDialog.provider === "openrouter"
                Text {
                    text: qsTr("Key")
                    font.pixelSize: 12
                    color: theme.foreground
                    Layout.preferredWidth: 90
                }
                TextField {
                    id: keyField
                    Layout.fillWidth: true
                    echoMode: TextInput.Password
                    onAccepted: smartSearchDialog.accept()
                }
            }

            RowLayout {
                spacing: 10
                visible: smartSearchDialog.provider === "local"
                Text {
                    text: qsTr("Address")
                    font.pixelSize: 12
                    color: theme.foreground
                    Layout.preferredWidth: 90
                }
                TextField {
                    Layout.fillWidth: true
                    text: smartSearchDialog.endpoint
                    placeholderText: "http://127.0.0.1:11434/v1/chat/completions"
                    onTextEdited: smartSearchDialog.endpoint = text
                }
            }

            Text {
                Layout.fillWidth: true
                visible: smartSearchDialog.provider !== "off"
                text: qsTr("The key is kept in this app's settings file, in your home directory, readable by you alone.")
                wrapMode: Text.Wrap
                font.pixelSize: 10
                color: Style.muted
            }

            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Button {
                    text: qsTr("Cancel")
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    onClicked: smartSearchDialog.reject()
                }
                Button {
                    id: saveAssistant
                    text: qsTr("Save")
                    highlighted: true
                    Material.roundedScale: theme.radius
                    focusPolicy: Qt.NoFocus
                    onClicked: smartSearchDialog.accept()
                    contentItem: Text {
                        text: saveAssistant.text
                        font: saveAssistant.font
                        color: theme.accentForeground
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }

        onAccepted: {
            assistant.setProvider(smartSearchDialog.provider);
            assistant.setModel(smartSearchDialog.model);
            if (smartSearchDialog.provider === "local")
                assistant.setEndpoint(smartSearchDialog.endpoint);
            if (keyField.text !== "")
                assistant.setApiKey(keyField.text);
        }
    }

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
    // The menu key, for the keyboard: the same menu the right button opens.
    Shortcut { sequence: "Shift+F10"; enabled: !win.typing && backend.fileCount > 0; onActivated: win.openContextMenu(backend.selectedIndex) }
    Shortcut { sequence: "Ctrl+Alt+T"; enabled: !win.typing; onActivated: backend.openTerminal(backend.current.folder || backend.folder) }
    Shortcut { sequence: "Ctrl+,"; onActivated: smartSearchDialog.open() }
    Shortcut { sequence: "Ctrl+D"; enabled: !win.typing && backend.query !== ""; onActivated: saveSearchDialog.open() }
    Shortcut { sequence: "Ctrl+C"; enabled: !win.typing; onActivated: backend.copyToClipboard(win.pickedPaths()) }
    Shortcut { sequence: "Ctrl+X"; enabled: !win.typing; onActivated: backend.cutToClipboard(win.pickedPaths()) }
    Shortcut { sequence: "Ctrl+Z"; enabled: !win.typing; onActivated: backend.undo() }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+Right"; enabled: !win.typing; onActivated: backend.goForward() }
    Shortcut { sequence: "Alt+Right"; enabled: !win.typing; onActivated: backend.goForward() }
    Shortcut { sequence: "/"; enabled: !win.typing; onActivated: win.focusSearch() }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.focusSearch() }
    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: win.picked = ({}) }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.goBack() }
    Shortcut { sequence: "Alt+Up"; enabled: !win.typing; onActivated: backend.goUp() }
    Shortcut { sequence: "H"; enabled: !win.typing; onActivated: backend.goHome() }
    Shortcut { sequence: "R"; enabled: !win.typing; onActivated: backend.setSection("recents") }
    Shortcut { sequence: "T"; enabled: !win.typing; onActivated: backend.setSection("storage") }
    Shortcut { sequence: "Ctrl+E"; enabled: !win.typing; onActivated: backend.setSection("computer") }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.typing; onActivated: backend.setShowHidden(!backend.showHidden) }
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: backend.setSection("images") }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: backend.setSection("videos") }
    Shortcut { sequence: "3"; enabled: !win.typing; onActivated: backend.setSection("music") }
    Shortcut { sequence: "4"; enabled: !win.typing; onActivated: backend.setSection("documents") }
    Shortcut { sequence: "5"; enabled: !win.typing; onActivated: backend.setSection("archives") }
    Shortcut { sequence: "6"; enabled: !win.typing; onActivated: backend.setSection("apps") }
    Shortcut { sequence: "D"; enabled: !win.typing; onActivated: backend.setSection("duplicates") }
    Shortcut { sequence: "C"; enabled: !win.typing; onActivated: backend.setSection("cleanup") }
    Shortcut { sequence: "V"; enabled: !win.typing; onActivated: backend.cycleLayout() }
    Shortcut { sequence: "G"; enabled: !win.typing; onActivated: backend.setLayout("grid") }
    Shortcut { sequence: "L"; enabled: !win.typing; onActivated: backend.setLayout("list") }
    Shortcut { sequence: "Ctrl+1"; onActivated: backend.setLayout("grid") }
    Shortcut { sequence: "Ctrl+2"; onActivated: backend.setLayout("list") }
    Shortcut { sequence: "Ctrl+3"; onActivated: backend.setLayout("columns") }
    Shortcut { sequence: "Ctrl+L"; onActivated: backend.setSection("computer") }
    Shortcut { sequence: "Up"; enabled: !win.typing && !quickLook.opened && backend.view === "library" && backend.layout === "columns"; onActivated: backend.selectNext(-1) }
    Shortcut { sequence: "Down"; enabled: !win.typing && !quickLook.opened && backend.view === "library" && backend.layout === "columns"; onActivated: backend.selectNext(1) }
    Shortcut { sequence: "Right"; enabled: !win.typing && !quickLook.opened && backend.view === "library" && backend.layout === "columns"; onActivated: millerView.stepRight() }
    Shortcut { sequence: "Left"; enabled: !win.typing && !quickLook.opened && backend.view === "library" && backend.layout === "columns"; onActivated: millerView.stepLeft() }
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
