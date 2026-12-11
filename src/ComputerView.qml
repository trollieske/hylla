import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// The whole machine, the way a file manager has always shown it: every volume
// that is mounted, its free space, and a field to type any path into. The
// library is a convenience on top of this, not a fence around it.
Flickable {
    id: view

    clip: true
    contentHeight: column.implicitHeight + 40
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    readonly property color muted: Style.secondary
    signal context(var place)
    signal connectServerAsked()
    readonly property int columns: width < 760 ? 1 : 2

    Column {
        id: column
        x: 24
        y: 16
        width: view.width - 48
        spacing: 16

        // Any path, typed. `~` means the home folder, and a file means the
        // folder it lives in.
        Rectangle {
            width: parent.width
            height: 44
            radius: Style.radius
            color: Style.panel
            border.width: 1
            border.color: pathField.activeFocus ? theme.accent : Style.border
            Behavior on border.color { ColorAnimation { duration: 120 } }

            Glyph {
                id: pathGlyph
                name: "folder"
                size: 15
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                color: Style.secondary
            }

            TextField {
                id: pathField
                objectName: "pathField"
                anchors.left: pathGlyph.right
                anchors.leftMargin: 10
                anchors.right: goButton.left
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                placeholderText: qsTr("Go to a folder: /, ~/Documents, /run/media/…")
                color: theme.foreground
                font.pixelSize: 12
                background: Item {}
                padding: 0
                onAccepted: {
                    backend.goToPath(text);
                    text = "";
                }
            }

            Rectangle {
                id: goButton
                anchors.right: parent.right
                anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                width: goLabel.implicitWidth + 24
                height: 30
                radius: Style.controlRadius
                color: goHover.containsMouse ? Style.controlHover : Style.control
                border.width: 1
                border.color: Style.border

                Text {
                    id: goLabel
                    anchors.centerIn: parent
                    text: qsTr("Go")
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: theme.foreground
                }
                MouseArea {
                    id: goHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        backend.goToPath(pathField.text);
                        pathField.text = "";
                    }
                }
            }
        }

        Text {
            text: qsTr("Volumes")
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: theme.foreground
        }

        Grid {
            id: places
            width: parent.width
            columns: view.columns
            spacing: 12

            readonly property int cardWidth: Math.floor((width - (columns - 1) * spacing) / columns)

            Repeater {
                model: backend.places

                delegate: Rectangle {
                    id: place
                    required property var modelData
                    readonly property string dropPath: modelData.path
                    width: places.cardWidth
                    height: 96
                    radius: Style.radius
                    color: Style.panel
                    border.width: 1
                    border.color: placePointer.containsMouse ? Style.accentHairline : Style.border
                    Behavior on border.color { ColorAnimation { duration: 140 } }

                    Rectangle {
                        anchors.fill: parent
                        radius: place.radius
                        color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.05)
                        opacity: placePointer.containsMouse ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
                    }

                    Rectangle {
                        id: badge
                        width: 40
                        height: 40
                        radius: Math.min(9, Style.radius)
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 16
                        color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)

                        Glyph {
                            anchors.centerIn: parent
                            name: place.modelData.kind === "home" ? "home" : place.modelData.kind === "external" ? "download" : "disk"
                            size: 19
                            color: theme.accent
                        }
                    }

                    Column {
                        anchors.left: badge.right
                        anchors.leftMargin: 14
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.top: parent.top
                        anchors.topMargin: 16
                        spacing: 2

                        Text {
                            width: parent.width
                            text: place.modelData.name
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: theme.foreground
                            elide: Text.ElideRight
                        }
                        Text {
                            width: parent.width
                            text: place.modelData.path
                            font.pixelSize: 10
                            color: view.muted
                            elide: Text.ElideMiddle
                        }
                    }

                    // How full the volume is, in the accent, with the numbers
                    // beside it rather than instead of it.
                    Item {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 14
                        height: 20

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.top
                            anchors.bottomMargin: 6
                            height: 6
                            radius: 3
                            color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.12)
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.bottom: parent.top
                            anchors.bottomMargin: 6
                            height: 6
                            radius: 3
                            width: Math.max(2, parent.width * Math.min(1, place.modelData.usedShare))
                            color: theme.accent
                            opacity: 0.85
                            Behavior on width { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            text: qsTr("%1 free of %2").arg(place.modelData.freeText).arg(place.modelData.sizeText)
                            font.pixelSize: 10
                            color: view.muted
                        }
                    }

                    DropArea {
                        id: placeDrop
                        anchors.fill: parent
                        onEntered: drag => {
                            drag.accept(Qt.MoveAction);
                            win.dropTargetPath = place.modelData.path;
                        }
                        onExited: if (win.dropTargetPath === place.modelData.path)
                            win.dropTargetPath = "";
                        onDropped: drop => {
                            const sources = backend.dropSources(drop.urls);
                            if (sources.length > 0)
                                backend.movePaths(sources, place.modelData.path);
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 1
                        radius: place.radius
                        color: Style.dropFill
                        border.width: 2
                        border.color: theme.accent
                        visible: win.dropTargetPath === place.modelData.path || placeDrop.containsDrag
                        z: 5
                    }

                    MouseArea {
                        id: placePointer
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton)
                                view.context(place.modelData);
                            else
                                backend.navigate(place.modelData.path);
                        }
                    }
                }
            }
        }

        // Opt-in Network folders, Tailnet & Cloud services — off by default so
        // nobody gets sidebar clutter they don't use.
        Rectangle {
            width: parent.width
            height: netCardCol.implicitHeight + 28
            radius: Style.radius
            color: Style.panel
            border.width: 1
            border.color: Style.border

            ColumnLayout {
                id: netCardCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Glyph {
                        name: "network"
                        size: 16
                        color: theme.accent
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: qsTr("Network, Tailnet & Cloud")
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: theme.foreground
                        }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("Optional integrations — enable only what you use; they appear in the sidebar once turned on.")
                            font.pixelSize: 10
                            color: Style.muted
                            wrapMode: Text.Wrap
                        }
                    }

                    Rectangle {
                        Layout.preferredHeight: 30
                        Layout.preferredWidth: connectBtnText.implicitWidth + 22
                        radius: Style.controlRadius
                        color: connectBtnHover.containsMouse ? Style.controlHover : Style.control
                        border.width: 1
                        border.color: Style.border

                        Text {
                            id: connectBtnText
                            anchors.centerIn: parent
                            text: qsTr("Connect to server…")
                            font.pixelSize: 11
                            font.weight: Font.Medium
                            color: theme.foreground
                        }
                        MouseArea {
                            id: connectBtnHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: view.connectServerAsked()
                        }
                    }
                }

                // Three clean opt-in toggle rows.
                Repeater {
                    model: [
                        {
                            key: "network",
                            icon: "server",
                            title: qsTr("Network folders"),
                            subtitle: qsTr("SMB / Windows shares, SFTP, WebDAV and FTP via GVfs"),
                            on: backend.networkEnabled
                        },
                        {
                            key: "tailnet",
                            icon: "network",
                            title: qsTr("Tailnet (Tailscale)"),
                            subtitle: qsTr("Browse online machines on your Tailnet over SFTP"),
                            on: backend.tailnetEnabled
                        },
                        {
                            key: "cloud",
                            icon: "cloud",
                            title: qsTr("Cloud storage"),
                            subtitle: qsTr("Auto-detect Dropbox, Nextcloud, OneDrive, Google Drive, Proton, iCloud & rclone"),
                            on: backend.cloudEnabled
                        }
                    ]

                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 10

                        Glyph {
                            name: modelData.icon
                            size: 15
                            color: modelData.on ? theme.accent : Style.secondary
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: modelData.title
                                font.pixelSize: 12
                                font.weight: Font.Medium
                                color: theme.foreground
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.subtitle
                                font.pixelSize: 10
                                color: Style.muted
                                elide: Text.ElideRight
                            }
                        }
                        Switch {
                            checked: modelData.on
                            focusPolicy: Qt.NoFocus
                            onToggled: {
                                if (modelData.key === "network")
                                    backend.setNetworkEnabled(checked);
                                else if (modelData.key === "tailnet")
                                    backend.setTailnetEnabled(checked);
                                else if (modelData.key === "cloud")
                                    backend.setCloudEnabled(checked);
                            }
                        }
                    }
                }

                // Live summary of discovered items when any integration is enabled.
                RowLayout {
                    Layout.fillWidth: true
                    visible: backend.networkEnabled || backend.tailnetEnabled || backend.cloudEnabled
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        text: backend.networkBusy ? qsTr("Checking network & cloud…")
                              : qsTr("%1 shares · %2 Tailnet peers · %3 cloud")
                                  .arg(backend.networkLocations.length)
                                  .arg(backend.tailnetPeers.length)
                                  .arg(backend.cloudServices.length)
                        font.pixelSize: 10
                        color: Style.secondary
                    }

                    Text {
                        text: qsTr("Refresh")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: theme.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -6
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.refreshNetwork()
                        }
                    }
                }
            }
        }

        // Hidden files are part of the machine too; the shortcut is the
        // switch, and this says which way it is set.
        RowLayout {
            width: parent.width
            spacing: 10

            CheckBox {
                id: hiddenBox
                text: qsTr("Show hidden files")
                checked: backend.showHidden
                font.pixelSize: 11
                Material.roundedScale: theme.radius
                onToggled: backend.setShowHidden(checked)
            }
            Item { Layout.fillWidth: true }
            Text {
                text: qsTr("Ctrl+H")
                font.pixelSize: 10
                color: Style.muted
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("Folders here open in the same window, with the same search, quick look and right-click. Nothing is off limits — the library is only the part of the machine Hylla reads ahead of time.")
            font.pixelSize: 10
            color: Style.muted
        }
    }
}
