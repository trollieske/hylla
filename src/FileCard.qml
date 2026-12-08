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

    property real edge: 200
    property bool current: false
    property bool picked: false
    property bool previewActive: false

    signal activated()
    signal clicked(int modifiers)
    signal contextAsked()

    width: edge
    height: edge + 52

    readonly property color panel: Style.panel
    readonly property bool hasThumb: thumb !== ""

    // Dragging a card takes the file with it, into a mail, a chat or another
    // file manager. Dragging is what a press that moves does; a press that
    // doesn't is a click.
    Drag.active: pointer.drag.active
    Drag.dragType: Drag.Automatic
    Drag.supportedActions: Qt.CopyAction
    Drag.mimeData: ({ "text/uri-list": [path] })
    Drag.hotSpot.x: card.width / 2
    Drag.hotSpot.y: card.height / 2

    Rectangle {
        id: tile
        width: card.edge
        height: card.edge
        radius: theme.radius
        color: card.panel
        border.width: card.current || card.picked ? 2 : 0
        border.color: theme.accent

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
                color: Style.secondary
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: card.kind
                font.pixelSize: Math.max(9, Math.round(card.edge / 18))
                font.letterSpacing: 1
                font.weight: Font.DemiBold
                color: Style.secondary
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
        text: card.name
        font.pixelSize: 13
        font.weight: card.current ? Font.DemiBold : Font.Medium
        color: card.current || card.picked ? theme.accent : theme.foreground
        elide: Text.ElideMiddle
        maximumLineCount: 1
        wrapMode: Text.NoWrap
    }

    Text {
        anchors.top: tile.bottom
        anchors.topMargin: 25
        width: card.edge
        text: card.kind + " · " + card.sizeText
        font.pixelSize: 11
        color: Style.secondary
        elide: Text.ElideRight
    }

    HoverHandler { id: hover }

    MouseArea {
        id: pointer
        anchors.fill: parent
        drag.target: card
        drag.threshold: 12
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => {
            card.clicked(mouse.modifiers)
            if (mouse.button === Qt.RightButton)
                card.contextAsked()
        }
        onDoubleClicked: card.activated()
    }
}
