import QtQuick
import QtQuick.Controls
import "style"

// One file on a shelf: a picture when there is one, and the kind of file on a
// colored card when there isn't. The name goes over two lines, the way a real
// file name needs it, and the second line says what it is and how big.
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
    // A drag carries file URLs, which is what every other program expects to
    // receive and what this app reads back out of a drop.
    readonly property var dragFileUrls: dragUrls.map(function (one) { return backend.urlFor(one); })
    property real edge: 200
    property bool current: false
    property bool picked: false
    property bool previewActive: false

    signal activated()
    signal clicked(int modifiers)
    signal contextAsked()

    width: edge
    height: edge + 52

    readonly property bool hasThumb: thumb !== ""
    // A card without a picture says what kind of file it is in that kind's own
    // color, so a shelf of spreadsheets and a shelf of PDFs don't look alike.
    readonly property color kindColor: {
        const name = kind.toLowerCase();
        if (name === "pdf")
            return theme.colors.red || Style.secondary;
        if (["xls", "xlsx", "csv", "tsv", "ods"].indexOf(name) >= 0)
            return theme.colors.green || Style.secondary;
        if (["ppt", "pptx", "odp"].indexOf(name) >= 0)
            return theme.colors.orange || Style.secondary;
        if (["zip", "tar", "gz", "zst", "7z", "rar", "xz", "bz2", "iso"].indexOf(name) >= 0)
            return theme.colors.magenta || Style.secondary;
        if (["doc", "docx", "odt", "rtf", "txt", "md", "org", "tex", "json", "yaml", "yml", "toml"].indexOf(name) >= 0)
            return theme.colors.blue || Style.secondary;
        if (isDir)
            return theme.accent;
        return Style.secondary;
    }

    // Dragging a card takes the file with it, into a mail, a chat, another
    // file manager or a folder in this window — and the picture under the
    // pointer is the card itself, the way a file manager shows it. The card
    // stays where it is: the drag rides on a tiny invisible proxy.
    Drag.active: pointer.drag.active
    // Internal, so the gesture stays ours: the card under the pointer keeps
    // following it, and the folders in this window are the ones that take it.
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
        radius: theme.radius
        color: Style.panel
        border.width: card.current || card.picked ? 2 : 0
        border.color: theme.accent
        scale: hover.hovered && !card.current && !card.picked ? 1.015 : 1
        Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

        Image {
            id: picture
            anchors.fill: parent
            anchors.margins: tile.border.width
            source: card.hasThumb ? card.thumb : ""
            sourceSize.width: Math.min(640, Math.round(card.edge * 1.6))
            sourceSize.height: Math.min(640, Math.round(card.edge * 1.6))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            // A picture that fails to load leaves the file's kind on the card,
            // never an empty square.
            visible: status === Image.Ready
        }

        Column {
            anchors.centerIn: parent
            spacing: 10
            visible: !picture.visible
            opacity: 0.9

            Glyph {
                anchors.horizontalCenter: parent.horizontalCenter
                name: card.isDir ? "folder" : card.preview === "audio" ? "music" : card.preview === "video" ? "videos" : card.preview === "image" ? "images" : card.kind === "PDF" ? "documents" : "documents"
                size: Math.min(44, Math.round(card.edge / 4))
                color: card.kindColor
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.kind
                font.pixelSize: Math.max(9, Math.round(card.edge / 18))
                font.letterSpacing: 1
                font.weight: Font.DemiBold
                color: card.kindColor
            }
        }

        // Hovering lifts the card a little, the way a shelf's things stand out
        // when you reach for one.
        Rectangle {
            anchors.fill: parent
            radius: tile.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.22)
            opacity: hover.hovered && !card.current && !card.picked ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 90 } }
        }
    }

    Text {
        anchors.top: tile.bottom
        anchors.topMargin: 8
        width: card.edge
        visible: win.renameRow !== card.entryRow
        text: card.name
        font.pixelSize: 13
        font.weight: card.current ? Font.DemiBold : Font.Medium
        color: card.current || card.picked ? theme.accent : theme.foreground
        elide: Text.ElideMiddle
        maximumLineCount: 1
        wrapMode: Text.NoWrap
    }

    // Renaming happens where the name is, the way a file manager does it.
    TextField {
        id: renameField
        anchors.top: tile.bottom
        anchors.topMargin: 4
        width: card.edge
        height: 22
        visible: win.renameRow === card.entryRow
        text: card.name
        font.pixelSize: 12
        color: theme.foreground
        padding: 2
        selectByMouse: true
        background: Rectangle {
            color: theme.colors.selection
            border.width: 1
            border.color: theme.accent
            radius: Math.min(4, theme.radius)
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
        anchors.topMargin: 25
        width: card.edge
        text: card.sizeText === "" ? card.kind : card.kind + " · " + card.sizeText
        font.pixelSize: 11
        color: Style.secondary
        elide: Text.ElideRight
    }

    // A folder is somewhere to drop things, and says so while something is
    // over it.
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
            if (!sources.isEmpty())
                backend.movePaths(sources, card.path);
        }
    }

    // The folder you are over: a ring around the picture, drawn outside the
    // selection border so it reads even when the folder is already picked.
    Rectangle {
        anchors.fill: tile
        anchors.margins: -4
        radius: theme.radius + 4
        color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.26)
        border.width: 3
        border.color: theme.accent
        visible: card.isDir && win.dropTargetPath === card.path
        z: 6
    }

    HoverHandler { id: hover }

    MouseArea {
        id: pointer
        anchors.fill: parent
        // A tiny proxy is the drag's target — it only makes drag.active true.
        // The ghost itself is placed by hand, so it follows the pointer no
        // matter what the platform does with the gesture.
        drag.target: dragProxy
        drag.threshold: 8
        // Without this the grid takes the gesture back after a few pixels and
        // the drag never gets going.
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onPressed: win.beginDrag(card.picked ? qsTr("%n files", "", Object.keys(win.picked).length) : card.name,
                                 card.isDir ? qsTr("Folder") : card.kind + " · " + card.sizeText,
                                 card.isDir ? "folder"
                                     : card.preview === "image" ? "images"
                                     : card.preview === "video" ? "videos"
                                     : card.preview === "audio" ? "music" : "documents",
                                 card, dragUrls)
        onPositionChanged: mouse => {
            if (!pointer.drag.active)
                return;
            win.dragActive = true;
            // Beside the pointer, never under it: a card under the pointer is
            // what stopped the folder it was over from lighting up.
            const at = mapToItem(null, mouse.x, mouse.y);
            win.dragGhostItem.x = at.x + 16;
            win.dragGhostItem.y = at.y + 14;
            win.dropTargetPath = backend.dropTargetAt(win, at.x, at.y);
        }
        onReleased: {
            win.endDrag();
            backend.setDragPaths([]);
        }
        onCanceled: {
            win.endDrag();
            backend.setDragPaths([]);
        }
        onClicked: mouse => {
            card.clicked(mouse.modifiers)
            if (mouse.button === Qt.RightButton)
                card.contextAsked()
        }
        onDoubleClicked: card.activated()
    }
}
