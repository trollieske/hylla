import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import QtMultimedia
import "style"

// A bigger look at one file without leaving the window: a picture as big as
// the screen allows, a video that plays here, the beginning of a text, and the
// details underneath.
Item {
    id: quick

    property var file: ({})
    signal close()

    readonly property color muted: Style.secondary
    readonly property string preview: file.preview !== undefined ? String(file.preview) : "none"
    readonly property string thumb: file.thumb !== undefined ? String(file.thumb) : ""
    readonly property bool video: preview === "video"

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // What it is, and the way out.
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: quick.file.name || ""
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideMiddle
                }
                Text {
                    Layout.fillWidth: true
                    text: [quick.file.kind, quick.file.sizeText, quick.file.dimensions, quick.file.duration]
                        .filter(function (part) { return part; }).join(" · ")
                    font.pixelSize: 11
                    color: quick.muted
                }
            }

            Text {
                text: qsTr("%1 of %2").arg(backend.selectedIndex + 1).arg(backend.fileCount)
                font.pixelSize: 11
                color: quick.muted
            }

            Glyph {
                name: "back"
                size: 16
                color: theme.foreground
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.selectNext(-1)
                }
            }

            Glyph {
                name: "forward"
                size: 16
                color: theme.foreground
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.selectNext(1)
                }
            }

            Glyph {
                name: "close"
                size: 16
                color: theme.foreground
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -8
                    cursorShape: Qt.PointingHandCursor
                    onClicked: quick.close()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Style.hairline
        }

        // The file itself.
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 16

            Image {
                id: big
                anchors.fill: parent
                source: quick.thumb !== "" && !quick.video ? quick.thumb : ""
                sourceSize.width: 1600
                sourceSize.height: 1600
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                visible: status === Image.Ready && !quick.video
            }

            // A video plays here, and the player is only made when a video is
            // first looked at: starting Qt's media backend probes the GPU, and
            // no window should pay for that before it has to.
            Loader {
                id: videoLoader
                anchors.fill: parent
                active: false
                visible: quick.video

                sourceComponent: Component {
                    Item {
                        MediaPlayer {
                            id: video
                            source: quick.video ? backend.urlFor(quick.file.path) : ""
                            autoPlay: true
                            audioOutput: AudioOutput {}
                            videoOutput: videoOut
                        }
                        VideoOutput {
                            id: videoOut
                            anchors.fill: parent
                            fillMode: VideoOutput.PreserveAspectFit
                        }
                    }
                }
            }

            Flickable {
                id: textBox
                anchors.fill: parent
                visible: quick.preview === "text"
                clip: true
                contentHeight: textBody.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                Text {
                    id: textBody
                    width: textBox.width
                    text: quick.file.text || ""
                    font.pixelSize: 12
                    font.family: "monospace"
                    color: theme.foreground
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    padding: 8
                }
            }

            Glyph {
                anchors.centerIn: parent
                visible: !big.visible && !quick.video && quick.preview !== "text"
                name: quick.preview === "audio" ? "music" : "documents"
                size: 60
                color: quick.muted
                opacity: 0.7
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Style.hairline
        }

        // Open it, or show where it lives.
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 16
            spacing: 8

            Text {
                Layout.fillWidth: true
                text: quick.file.path || ""
                font.pixelSize: 10
                color: quick.muted
                elide: Text.ElideMiddle
            }

            Button {
                text: quick.preview === "audio" ? qsTr("Play") : qsTr("Open")
                font.pixelSize: 11
                Material.roundedScale: theme.radius
                focusPolicy: Qt.NoFocus
                onClicked: quick.preview === "audio" ? backend.play(backend.selectedIndex) : backend.open(backend.selectedIndex)
            }
            Button {
                text: qsTr("Show in folder")
                font.pixelSize: 11
                Material.roundedScale: theme.radius
                focusPolicy: Qt.NoFocus
                onClicked: backend.reveal(backend.selectedIndex)
            }
        }
    }

    onVideoChanged: if (video)
        videoLoader.active = true

    Component.onCompleted: if (video)
        videoLoader.active = true
}
