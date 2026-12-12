import QtQuick

// Hysterical "Hollywood Mode" (Settings -> General, or Ctrl+Shift+H):
// Over-the-top 90s/2000s movie-hacker HUD with Matrix hex rain, sweeping laser
// scan beam, CRT scanlines, absurd live mainframe terminal log, corner
// targeting reticles, ACCESS GRANTED flashes AND synthesized retro PipeWire
// hacker audio! Zero CPU/GPU/sound when turned off or unfocused.
Item {
    id: hud
    visible: backend.hollywoodMode
    enabled: false // Purely visual overlay; never blocks clicks or drags.
    z: 950

    readonly property bool activeRun: backend.hollywoodMode && win.active
    readonly property color neon: theme.light ? "#0066FF" : "#00FF88"
    property int tick: 0
    property string flashText: ""
    property real flashOpacity: 0

    readonly property var hackerLogs: [
        "BYPASSING GIBSON MAINFRAME FIREWALL...",
        "ROUTING PACKETS: OSLO -> TOKYO -> ORBITAL-7",
        "INJECTING QUANTUM SQL INTO THE MATRIX...",
        "ENHANCING THUMBNAIL PIXELS 400%...",
        "DECRYPTING RSA-8192 BY HAND [OK]",
        "OVERCLOCKING M.2 FLUX CAPACITOR...",
        "COUNTER-TRACE DEPLOYED :: TRACE 0.00%",
        "MOUNTING ORBITAL SATELLITE UPLINK...",
        "COMPILING ZERO-DAY IN REALTIME...",
        "MAINFRAME STATUS: COMPLETELY OWNED"
    ]

    function triggerFlash(label, sfx) {
        if (!backend.hollywoodMode)
            return;
        flashText = label;
        flashAnim.restart();
        if (sfx)
            backend.playHackerSfx(sfx);
    }

    Timer {
        interval: 150
        repeat: true
        running: hud.activeRun
        onTriggered: hud.tick = (hud.tick + 1) % 999999
    }

    Connections {
        target: backend
        function onViewChanged() {
            const name = (backend.title !== "" ? backend.title : "MAINFRAME").toUpperCase();
            hud.triggerFlash("ACCESS GRANTED // SECTOR: " + name, "breach");
        }
        function onSelectedChanged() {
            if (backend.hollywoodMode && backend.selectedIndex >= 0)
                backend.playHackerSfx("click");
        }
        function onQueryChanged() {
            if (backend.query !== "")
                hud.triggerFlash("NEURAL SCAN // MATCHING: " + backend.query.toUpperCase(), "scan");
        }
        function onMessageChanged() {
            if (backend.message !== "" && backend.message.indexOf("HOLLYWOOD") < 0)
                hud.triggerFlash("PAYLOAD // " + backend.message.toUpperCase(), "transfer");
        }
    }

    SequentialAnimation {
        id: flashAnim
        NumberAnimation { target: hud; property: "flashOpacity"; from: 0; to: 1; duration: 95; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 850 }
        NumberAnimation { target: hud; property: "flashOpacity"; from: 1; to: 0; duration: 260; easing.type: Easing.InCubic }
    }

    // Subtle Matrix hex rain columns along the far left & right edges (keeps content readable).
    Repeater {
        model: [10, 26, hud.width - 28, hud.width - 44]
        delegate: Text {
            required property real modelData
            required property int index
            x: modelData
            y: 62
            width: 18
            height: hud.height - 120
            clip: true
            opacity: theme.light ? 0.14 : 0.17
            color: hud.neon
            font.family: "monospace"
            font.pixelSize: 9
            lineHeight: 1.35
            text: {
                let s = "";
                const hex = "0123456789ABCDEF";
                for (let r = 0; r < 38; ++r) {
                    const v = (hud.tick + r * 7 + index * 19) & 255;
                    s += hex[(v >> 4) & 15] + hex[v & 15] + "\n";
                }
                return s;
            }
        }
    }

    // Subtle CRT scanline grid.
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
        height: 48
        y: -48
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.84; color: Qt.rgba(hud.neon.r, hud.neon.g, hud.neon.b, 0.09) }
            GradientStop { position: 1.0; color: Qt.rgba(hud.neon.r, hud.neon.g, hud.neon.b, 0.40) }
        }

        NumberAnimation on y {
            from: -48
            to: hud.height + 48
            duration: 3200
            loops: Animation.Infinite
            running: hud.activeRun
        }
    }

    // Glowing neon outer frame.
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 2
        border.color: Qt.rgba(hud.neon.r, hud.neon.g, hud.neon.b, 0.42)
    }

    // Absurd live Hollywood hacker terminal feed (bottom-center-right, stays clear of buttons).
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36
        anchors.right: parent.right
        anchors.rightMargin: 16
        height: 42
        width: Math.min(360, hudLogCol.implicitWidth + 22)
        radius: 5
        color: Qt.rgba(0, 0, 0, 0.78)
        border.width: 1
        border.color: Qt.rgba(hud.neon.r, hud.neon.g, hud.neon.b, 0.75)

        Column {
            id: hudLogCol
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 10
            spacing: 2

            Text {
                font.family: "monospace"
                font.pixelSize: 9
                color: hud.neon
                opacity: 0.65
                text: "> " + hud.hackerLogs[Math.floor(hud.tick / 14) % hud.hackerLogs.length]
            }
            Text {
                font.family: "monospace"
                font.pixelSize: 9
                font.weight: Font.Bold
                color: hud.neon
                text: "> " + hud.hackerLogs[(Math.floor(hud.tick / 14) + 1) % hud.hackerLogs.length]
                      + ((hud.tick % 4) < 2 ? " ▌" : "")
            }
        }
    }

    // Bottom-center floating cyber telemetry pill.
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter
        height: 22
        width: telemetryRow.implicitWidth + 18
        radius: 4
        color: Qt.rgba(0, 0, 0, 0.80)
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
                text: "SYS://HYLLA-MAINFRAME  |  0x"
                      + ((0xA4F0 + hud.tick * 37) & 0xFFFF).toString(16).toUpperCase().padStart(4, "0")
                      + "  |  OBJ:" + backend.fileCount
                      + "  |  ENC:AES-256  |  TRACE:0%"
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

            Rectangle { x: 0; y: 0; width: 14; height: 2; color: hud.neon; opacity: 0.85 }
            Rectangle { x: 0; y: 0; width: 2; height: 14; color: hud.neon; opacity: 0.85 }
        }
    }

    // Dramatic movie-hacker ACCESS GRANTED flash banner.
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 66
        width: Math.min(parent.width - 80, flashLabel.implicitWidth + 38)
        height: 34
        radius: 6
        color: Qt.rgba(0, 0, 0, 0.88)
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
            font.letterSpacing: 1.3
            color: hud.neon
            elide: Text.ElideRight
        }
    }
}
