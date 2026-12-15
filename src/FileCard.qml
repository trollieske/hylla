import QtQuick
import QtQuick.Controls
import "style"

// One file on a shelf: a rounded framed preview tile when there is a picture,
// and a color-coded kind card when there isn't. Dragging follows the pointer
// with a floating ghost and lights up every valid drop target in the window.
Item {
    id: card

    required property int entryRow
    required property string name
    required property string path
    required property string thumb
    required property string kind
    required property string sizeText
    required property string preview
    required property bool isDir

    // What a drag over this card would land in.
    readonly property string dropPath: isDir ? path : ""

    // What a drag from this card carries: the whole pick when it is part of
    // one, and the card itself when it isn't.
    property var dragUrls: [path]
    readonly property var dragFileUrls: dragUrls.map(function (one) { return backend.urlFor(one); })
    property real edge: 200
    property bool current: false
    property bool picked: false
    property bool previewActive: false

    signal activated()
    signal clicked(int modifiers)
    signal contextAsked()

    width: edge
    height: edge + 54

    readonly property bool hasThumb: thumb !== ""
    readonly property bool isHighlighted: win.selectedCount > 0 ? card.picked : card.current
    readonly property bool isDropTarget: card.isDir && (win.dropTargetPath === card.path || folderDrop.containsDrag)

    readonly property color kindColor: {
        const lower = kind.toLowerCase();
        if (lower === "pdf")
            return theme.colors.red || Style.secondary;
        if (["xls", "xlsx", "csv", "tsv", "ods"].indexOf(lower) >= 0)
            return theme.colors.green || Style.secondary;
        if (["ppt", "pptx", "odp"].indexOf(lower) >= 0)
            return theme.colors.orange || Style.secondary;
        if (["zip", "tar", "gz", "zst", "7z", "rar", "xz", "bz2", "iso"].indexOf(lower) >= 0)
            return theme.colors.magenta || Style.secondary;
        if (["doc", "docx", "odt", "rtf", "txt", "md", "org", "tex", "json", "yaml", "yml", "toml"].indexOf(lower) >= 0)
            return theme.colors.blue || Style.secondary;
        if (isDir)
            return theme.accent;
        return Style.secondary;
    }

    Drag.active: pointer.drag.active
    Drag.dragType: Drag.Internal
    Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
    Drag.mimeData: ({ "text/uri-list": dragFileUrls })
    Drag.hotSpot.x: width / 2
    Drag.hotSpot.y: height / 2

    Item {
        id: dragProxy
        width: 1
        height: 1
        visible: false
    }

    Rectangle {
        id: tile
        width: card.edge
        height: card.edge
        radius: Style.radius
        color: card.isHighlighted ? Style.selection : Style.panel
        border.width: card.isHighlighted ? 2 : 1
        border.color: card.isHighlighted ? theme.accent : Style.border
        clip: true
        scale: hover.hovered && !card.isHighlighted ? 1.015 : 1
        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        Behavior on border.color { ColorAnimation { duration: 110 } }

        // Inset preview image so rounded tile corners always stay clean.
        Image {
            id: picture
            anchors.fill: parent
            anchors.margins: 5
            source: card.hasThumb ? card.thumb : ""
            sourceSize.width: Math.min(640, Math.round(card.edge * 1.6))
            sourceSize.height: Math.min(640, Math.round(card.edge * 1.6))
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: true
            smooth: true
            visible: status === Image.Ready && implicitWidth > 0
        }

        Column {
            anchors.centerIn: parent
            spacing: 10
            visible: !picture.visible
            opacity: 0.92

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(68, Math.round(card.edge * 0.34))
                height: width
                radius: Math.round(width * 0.28)
                color: Qt.rgba(card.kindColor.r, card.kindColor.g, card.kindColor.b, 0.14)

                Glyph {
                    anchors.centerIn: parent
                    name: card.isDir ? "folder" : card.preview === "audio" ? "music" : card.preview === "video" ? "videos" : card.preview === "image" ? "images" : "documents"
                    size: Math.min(36, Math.round(card.edge / 4.8))
                    color: card.kindColor
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.kind
                font.pixelSize: Math.max(10, Math.round(card.edge / 18))
                font.letterSpacing: 0.8
                font.weight: Font.DemiBold
                color: card.kindColor
            }
        }

        // Subtle hover sheen.
        Rectangle {
            anchors.fill: parent
            radius: tile.radius
            color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.04)
            opacity: hover.hovered && !card.isHighlighted ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 110 } }
        }

        // Clean multi-select checkbox circle: appears on hover or while multi-selecting
        // so removing 1 file after Ctrl+A is a single click without needing Ctrl.
        Rectangle {
            id: cardCheck
            visible: hover.hovered || win.selectedCount > 1 || card.picked
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.margins: 8
            width: 22
            height: 22
            radius: 11
            z: 10
            color: card.picked ? theme.accent : Qt.rgba(theme.background.r, theme.background.g, theme.background.b, 0.78)
            border.width: card.picked ? 0 : 1.5
            border.color: cardCheckMouse.containsMouse ? theme.accent : Style.border

            Glyph {
                anchors.centerIn: parent
                visible: card.picked
                name: "check"
                size: 13
                color: theme.accentForeground
            }

            MouseArea {
                id: cardCheckMouse
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: win.toggleRowPicked(card.entryRow)
            }
        }
    }

    // macOS Finder-style label pill when selected.
    Rectangle {
        id: namePill
        anchors.top: tile.bottom
        anchors.topMargin: 7
        anchors.horizontalCenter: tile.horizontalCenter
        width: Math.min(card.edge, nameText.implicitWidth + (card.isHighlighted ? 14 : 4))
        height: 20
        radius: Style.smallRadius
        visible: win.renameRow !== card.entryRow
        color: card.isHighlighted ? theme.accent : "transparent"
        Behavior on color { ColorAnimation { duration: 110 } }

        Text {
            id: nameText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, card.edge - (card.isHighlighted ? 14 : 4))
            horizontalAlignment: Text.AlignHCenter
            text: card.name
            font.pixelSize: 12
            font.weight: card.isHighlighted ? Font.DemiBold : Font.Medium
            color: card.isHighlighted ? theme.accentForeground : theme.foreground
            elide: Text.ElideMiddle
            maximumLineCount: 1
            wrapMode: Text.NoWrap
        }
    }

    // Inline rename right under the thumbnail.
    TextField {
        id: renameField
        anchors.top: tile.bottom
        anchors.topMargin: 5
        width: card.edge
        height: 24
        visible: win.renameRow === card.entryRow
        text: card.name
        font.pixelSize: 12
        color: theme.foreground
        padding: 3
        selectByMouse: true
        background: Rectangle {
            color: Style.selection
            border.width: 1.5
            border.color: theme.accent
            radius: Style.smallRadius
        }
        onVisibleChanged: if (visible) {
            forceActiveFocus();
            selectAll();
        }
        onAccepted: {
            backend.renamePath(card.path, text);
            win.renameRow = -1;
        }
        Keys.onEscapePressed: win.renameRow = -1
        Keys.onTabPressed: win.renameRow = -1
    }

    Text {
        anchors.top: tile.bottom
        anchors.topMargin: 29
        width: card.edge
        horizontalAlignment: Text.AlignHCenter
        text: card.sizeText === "" ? card.kind : card.kind + " · " + card.sizeText
        font.pixelSize: 10
        color: Style.muted
        elide: Text.ElideRight
    }

    // External drops onto a folder card.
    DropArea {
        id: folderDrop
        anchors.fill: parent
        enabled: card.isDir
        onEntered: drag => {
            drag.accept(Qt.MoveAction);
            if (card.isDir)
                win.dropTargetPath = card.path;
        }
        onExited: if (win.dropTargetPath === card.path)
            win.dropTargetPath = "";
        onDropped: drop => {
            const sources = backend.dropSources(drop.urls);
            if (sources.length > 0)
                backend.movePaths(sources, card.path);
        }
    }

    // Crisp drop ring drawn around the tile whenever a drag hovers over this folder.
    Rectangle {
        anchors.fill: tile
        anchors.margins: -3
        radius: Style.radius + 3
        color: Style.dropFill
        border.width: 2.5
        border.color: theme.accent
        visible: card.isDropTarget
        z: 6
    }

    HoverHandler { id: hover }

    MouseArea {
        id: pointer
        anchors.fill: parent
        drag.target: dragProxy
        drag.threshold: 8
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => {
            if (mouse.modifiers & Qt.AltModifier) {
                backend.startExternalDrag(win, dragUrls);
                return;
            }
            win.beginDrag(card.picked && Object.keys(win.picked).length > 1
                              ? qsTr("%n files", "", Object.keys(win.picked).length)
                              : card.name,
                          card.isDir ? qsTr("Folder") : card.kind + (card.sizeText ? " · " + card.sizeText : ""),
                          card.isDir ? "folder"
                              : card.preview === "image" ? "images"
                              : card.preview === "video" ? "videos"
                              : card.preview === "audio" ? "music" : "documents",
                          card, dragUrls);
        }
        onPositionChanged: mouse => {
            if (!pointer.drag.active)
                return;
            const at = mapToItem(null, mouse.x, mouse.y);
            win.updateDrag(at.x, at.y);
        }
        onReleased: mouse => {
            win.finishDrag(mouse.modifiers);
        }
        onCanceled: {
            win.endDrag();
            backend.setDragPaths([]);
        }
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                card.contextAsked();
            } else {
                card.clicked(mouse.modifiers);
            }
        }
        onDoubleClicked: card.activated()
    }
}
