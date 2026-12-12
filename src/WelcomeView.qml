import QtQuick
import QtQuick.Layouts

import "style"

// Editorial two-column welcome sheet: no gradient blobs, no generic SaaS card
// grids, no marketing buzzwords — just clear typography, real shortcuts, and
// one unmistakable primary action.
Item {
    id: welcome

    signal start()
    signal openFolder()

    Rectangle {
        id: sheet
        anchors.centerIn: parent
        width: Math.min(720, welcome.width - 48)
        height: Math.min(welcome.height - 48, 468)
        radius: Math.max(14, Style.radius)
        color: theme.background
        border.width: 1
        border.color: Style.border
        clip: true
        opacity: 0

        RowLayout {
            anchors.fill: parent
            spacing: 0

            // Left column: quiet architectural identity + personal credit.
            Item {
                Layout.preferredWidth: 252
                Layout.fillHeight: true

                Rectangle {
                    anchors.fill: parent
                    color: Style.sunken
                }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 28
                    spacing: 14

                    Image {
                        Layout.preferredWidth: 52
                        Layout.preferredHeight: 52
                        source: "qrc:/hylla.svg"
                        sourceSize.width: 104
                        sourceSize.height: 104
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }

                    Row {
                        spacing: 5
                        Text {
                            text: "HYLLA"
                            font.pixelSize: 20
                            font.weight: Font.Bold
                            font.letterSpacing: 3.2
                            color: theme.foreground
                        }
                        Rectangle {
                            width: 5
                            height: 5
                            radius: 2.5
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            color: theme.accent
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: qsTr("A fast, local file manager for Omarchy. Browse in columns, search inside documents and screenshots, and keep your disk tidy without ever deleting permanently.")
                        font.pixelSize: 12
                        lineHeight: 1.45
                        color: Style.secondary
                        wrapMode: Text.Wrap
                    }

                    Item { Layout.fillHeight: true }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Style.hairline
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            Layout.fillWidth: true
                            text: qsTr("Thank you for trying Hylla. Feedback or kind words?")
                            font.pixelSize: 10
                            lineHeight: 1.35
                            color: Style.muted
                            wrapMode: Text.Wrap
                        }
                        Text {
                            text: "tomerik@larsendatasupport.no"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                            color: theme.accent
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.copyEmail("tomerik@larsendatasupport.no")
                            }
                        }
                    }
                }

                Rectangle {
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.right: parent.right
                    width: 1
                    color: Style.hairline
                }
            }

            // Right column: crisp hairline-separated capabilities & actions.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 28
                spacing: 0

                Text {
                    text: qsTr("WHAT YOU CAN DO")
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.4
                    color: Style.muted
                    Layout.bottomMargin: 14
                }

                Repeater {
                    model: [
                        {
                            title: qsTr("Columns, tabs & split panes"),
                            detail: qsTr("Resize columns, lasso-select files, drag between panes or out to other apps."),
                            keys: "Ctrl+T · Ctrl+Alt+N"
                        },
                        {
                            title: qsTr("Search inside your files"),
                            detail: qsTr("Plain English or Norwegian — reads PDFs, Office documents and screenshots locally."),
                            keys: "/"
                        },
                        {
                            title: qsTr("Archives & batch tools"),
                            detail: qsTr("Browse and unpack ZIP, 7Z, TAR and multi-part RARs, batch rename, or save workspaces."),
                            keys: "Ctrl+Shift+P"
                        },
                        {
                            title: qsTr("Optional cloud, Tailnet & servers"),
                            detail: qsTr("Dropbox, Nextcloud, OneDrive, Google Drive, Proton, iCloud, rclone, Tailscale & SMB/SFTP — off until enabled."),
                            keys: "Ctrl+,"
                        },
                        {
                            title: qsTr("Trash-safe clean up"),
                            detail: qsTr("Storage mosaic and duplicate finder. Everything goes to the trash and can be put back."),
                            keys: "T · D"
                        }
                    ]

                    delegate: Item {
                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        implicitHeight: rowCol.implicitHeight + 18

                        RowLayout {
                            id: rowCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 12

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: theme.foreground
                                    elide: Text.ElideRight
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.detail
                                    font.pixelSize: 11
                                    color: Style.secondary
                                    wrapMode: Text.Wrap
                                }
                            }

                            Text {
                                Layout.alignment: Qt.AlignTop
                                text: modelData.keys
                                font.pixelSize: 10
                                font.family: "monospace"
                                color: Style.muted
                            }
                        }

                        Rectangle {
                            visible: index < 4
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 1
                            color: Style.hairline
                            opacity: 0.7
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 12
                    spacing: 14

                    Text {
                        text: qsTr("Open Home folder")
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: homeLinkHover.containsMouse ? theme.foreground : Style.secondary
                        Behavior on color { ColorAnimation { duration: 100 } }
                        MouseArea {
                            id: homeLinkHover
                            anchors.fill: parent
                            anchors.margins: -6
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: welcome.openFolder()
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Rectangle {
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: startTxt.implicitWidth + 30
                        radius: Style.controlRadius
                        color: startHover.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent
                        scale: startHover.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                        Text {
                            id: startTxt
                            anchors.centerIn: parent
                            text: qsTr("Start looking")
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: theme.accentForeground
                        }
                        MouseArea {
                            id: startHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: welcome.start()
                        }
                    }
                }
            }
        }
    }

    NumberAnimation {
        id: fadeIn
        target: sheet
        property: "opacity"
        from: 0
        to: 1
        duration: 180
        easing.type: Easing.OutCubic
    }

    Component.onCompleted: fadeIn.start()
}
