import QtQuick

// Optional "Hollywood Mode" (Settings -> General, or Ctrl+Shift+H):
// Over-the-top movie-hacker HUD, sweeping laser scanline, live hex telemetry,
// corner targeting reticles and dramatic ACCESS GRANTED flashes. Zero overhead
// when turned off or unfocused.
Item {
    id: hud
    visible: backend.hollywoodMode
    enabled: false // Purely visual overlay; never blocks clicks or drags.
    z: 950

    readonly property bool activeRun: backend.hollywoodMode && win.active
    readonly property color neon: theme.light ? "#0066FF" : "#00FF88"
    readonly property color neonSoft: Qt.rgba(neon.r, neon.g, neon.b, theme.light ? 0.14 : 0.16)
    property int tick: 0
    property string flashText: ""
    property real flashOpacity: 0

    function triggerFlash(label) {
        if (!backend.hollywoodMode)
            return;
        flashText = label;
        flashAnim.restart();
    }

    Timer {
        interval: 160
        repeat: true
        running: hud.activeRun
        onTriggered: hud.tick = (hud.tick + 1) % 999999
    }

    Connections {
        target: backend
        function onViewChanged() {
            const name = (backend.title !== "" ? backend.title : "MAINFRAME").toUpperCase();
            hud.triggerFlash("ACCESS GRANTED // SECTOR: " + name);
        }
        function onQueryChanged() {
            if (backend.query !== "")
                hud.triggerFlash("NEURAL SCAN // MATCHING: " + backend.query.toUpperCase());
        }
        function onMessageChanged() {
            if (backend.message !== "")
                hud.triggerFlash("EXEC // " + backend.message.toUpperCase());
        }
    }

    SequentialAnimation {
        id: flashAnim
        NumberAnimation { target: hud; property: "flashOpacity"; from: 0; to: 1; duration: 110; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 900 }
        NumberAnimation { target: hud; property: "flashOpacity"; from: 1; to: 0; duration: 280; easing.type: Easing.InCubic }
    }

    // Subtle CRT scanline grid (lightweight static repeater, no shaders).
    Column {
        anchors.fill: parent
        spacing: 4
        opacity: theme.light ? 0.035 : 0.055
        Repeater {
            model: Math.min(260, Math.ceil(hud.height / 5))
            Rectangle { width: hud.width; height: 1; color: hud.neon }
        }
    }

    // Sweeping laser scan beam gliding down the screen.
    Rectangle {
        id: scanBeam
        width: parent.width
        height: 44
        y: -44
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.85; color: Qt.rgba(hud.neon.r, hud.neon.g, hud.neon.b, 0.08) }
            GradientStop { position: 1.0; color: Qt.rgba(hud.neon.r, hud.neon.g, hud.neon.b, 0.36) }
        }

        NumberAnimation on y {
            from: -44
            to: hud.height + 44
            duration: 3600
            loops: Animation.Infinite
            running: hud.activeRun
        }
    }

    // Glowing neon outer frame.
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 1.5
        border.color: Qt.rgba(hud.neon.r, hud.neon.g, hud.neon.b, 0.35)
    }

    // Bottom-center floating cyber telemetry pill (stays clear of toolbar buttons).
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        anchors.horizontalCenter: parent.horizontalCenter
        height: 22
        width: telemetryRow.implicitWidth + 18
        radius: 4
        color: Qt.rgba(0, 0, 0, theme.light ? 0.78 : 0.72)
        border.width: 1
        border.color: hud.neon

        Row {
            id: telemetryRow
            anchors.centerIn: parent
            spacing: 8

            Rectangle {
                width: 6; height: 6; radius: 3
                anchors.verticalCenter: parent.verticalCenter
                color: hud.neon
                opacity: (hud.tick % 4) < 2 ? 1.0 : 0.25
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: "monospace"
                font.pixelSize: 9
                font.weight: Font.DemiBold
                color: hud.neon
                text: "SYS://HYLLA-OS  |  0x"
                      + ((0xA4F0 + hud.tick * 37) & 0xFFFF).toString(16).toUpperCase().padStart(4, "0")
                      + "  |  OBJ:" + backend.fileCount
                      + "  |  TRACE:0%"
            }
        }
    }

    // Corner targeting brackets (4 corners).
    Repeater {
        model: [
            { ax: 8, ay: 8, rot: 0 },
            { ax: hud.width - 24, ay: 8, rot: 90 },
            { ax: hud.width - 24, ay: hud.height - 24, rot: 180 },
            { ax: 8, ay: hud.height - 24, rot: 270 }
        ]
        delegate: Item {
            required property var modelData
            x: modelData.ax
            y: modelData.ay
            width: 16
            height: 16
            rotation: modelData.rot

            Rectangle { x: 0; y: 0; width: 12; height: 2; color: hud.neon; opacity: 0.75 }
            Rectangle { x: 0; y: 0; width: 2; height: 12; color: hud.neon; opacity: 0.75 }
        }
    }

    // Dramatic movie-hacker ACCESS GRANTED flash banner.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 90
        width: Math.min(parent.width - 80, flashLabel.implicitWidth + 36)
        height: 32
        radius: 6
        color: Qt.rgba(0, 0, 0, 0.84)
        border.width: 1.5
        border.color: hud.neon
        visible: hud.flashOpacity > 0.01
        opacity: hud.flashOpacity

        Text {
            id: flashLabel
            anchors.centerIn: parent
            text: "▸ " + hud.flashText
            font.family: "monospace"
            font.pixelSize: 11
            font.weight: Font.Bold
            font.letterSpacing: 1.2
            color: hud.neon
            elide: Text.ElideRight
        }
    }
}
