import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import "style"

// The song playing, in the bottom of the window: play, pause, skip. The player
// is made the first time a song is asked for and then kept, so an app that
// never plays anything never starts Qt's media backend.
Rectangle {
    id: player

    property bool playing: false
    property bool started: false
    // The MediaPlayer inside the loader, once it has been made.
    property var media: null

    readonly property color muted: Style.secondary
    color: Style.panel

    Rectangle {
        width: parent.width
        height: 1
        color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.08)
    }

    Loader {
        id: mediaLoader
        active: false
        onLoaded: player.media = item

        sourceComponent: Component {
            MediaPlayer {
                audioOutput: AudioOutput {}
                onPlayingChanged: player.playing = playing
                onErrorOccurred: error => backend.setMessage(qsTr("Couldn't play that: %1").arg(errorString))
            }
        }
    }

    function start(path) {
        started = true;
        if (!mediaLoader.active) {
            mediaLoader.active = true;
            return; // onLoaded starts it
        }
        if (player.media) {
            player.media.source = backend.urlFor(path);
            player.media.play();
        }
    }

    Connections {
        target: backend
        function onPlayingChanged() {
            if (backend.playingPath === "") {
                if (player.media)
                    player.media.stop();
                return;
            }
            if (player.media) {
                player.media.source = backend.urlFor(backend.playingPath);
                player.media.play();
            } else {
                player.start(backend.playingPath);
            }
        }
    }

    Component.onCompleted: if (backend.playingPath !== "")
        start(backend.playingPath)

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        spacing: 14

        Rectangle {
            Layout.preferredWidth: 30
            Layout.preferredHeight: 30
            radius: 15
            color: theme.accent
            Glyph {
                anchors.centerIn: parent
                name: player.playing ? "pause" : "play"
                size: 15
                color: theme.accentForeground
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (!player.media)
                        return;
                    if (player.media.playbackState === MediaPlayer.PlayingState)
                        player.media.pause();
                    else
                        player.media.play();
                }
            }
        }

        Rectangle {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            color: "transparent"
            Glyph {
                anchors.centerIn: parent
                name: "back"
                size: 16
                color: player.muted
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: backend.playNext(-1)
            }
        }

        Rectangle {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            color: "transparent"
            Glyph {
                anchors.centerIn: parent
                name: "forward"
                size: 16
                color: player.muted
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: backend.playNext(1)
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: backend.playingName
                font.pixelSize: 12
                font.weight: Font.Medium
                color: theme.foreground
                elide: Text.ElideMiddle
            }
            Text {
                text: qsTr("Playing")
                font.pixelSize: 10
                color: player.muted
            }
        }

        Glyph {
            name: "close"
            size: 14
            color: player.muted
            MouseArea {
                anchors.fill: parent
                anchors.margins: -8
                cursorShape: Qt.PointingHandCursor
                onClicked: backend.setPlaying("")
            }
        }
    }
}
