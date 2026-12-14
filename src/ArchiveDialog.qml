import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// Universal Archive Browser & Extractor: peeks inside ZIP, 7Z, TAR.*, ISO, CAB,
// modern .part1.rar and legacy .rar+.r00/.r01 multi-part archives without
// extracting first, supports passwords, and unpacks cleanly into a subfolder.
Item {
    id: sheet

    property string archivePath: ""
    property bool intoSubfolder: true
    property string filterText: ""
    property bool showPasswordField: false
    signal closeAsked()

    readonly property var info: backend.archiveInfo || ({})
    readonly property var allEntries: info.entries || []
    readonly property var filteredEntries: {
        const q = filterText.trim().toLowerCase();
        if (q === "")
            return allEntries;
        return allEntries.filter(function (e) {
            return (e.path || "").toLowerCase().indexOf(q) >= 0;
        });
    }

    function openArchive(path) {
        archivePath = path;
        filterText = "";
        pwField.text = "";
        showPasswordField = false;
        intoSubfolder = true;
        backend.inspectArchive(path, "");
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Header: archive name, format + multi-part badge, packed/unpacked size, close.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 62

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 16
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 36
                    Layout.preferredHeight: 36
                    radius: 9
                    color: Qt.rgba(Style.categoryColor("archives").r, Style.categoryColor("archives").g, Style.categoryColor("archives").b, 0.18)
                    Glyph {
                        anchors.centerIn: parent
                        name: "archives"
                        size: 18
                        color: Style.categoryColor("archives")
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: sheet.info.name || backend.fileName(sheet.archivePath)
                            font.pixelSize: 15
                            font.weight: Font.DemiBold
                            color: theme.foreground
                            elide: Text.ElideMiddle
                        }

                        Rectangle {
                            visible: (sheet.info.format || "") !== ""
                            Layout.preferredHeight: 18
                            Layout.preferredWidth: fmtTxt.implicitWidth + 12
                            radius: 4
                            color: Style.accentSoft
                            border.width: 1
                            border.color: Style.accentHairline

                            Text {
                                id: fmtTxt
                                anchors.centerIn: parent
                                text: (sheet.info.format || "") + ((sheet.info.volumeCount || 1) > 1 ? " · " + qsTr("%n parts", "", sheet.info.volumeCount) : "")
                                font.pixelSize: 9
                                font.family: "monospace"
                                font.weight: Font.DemiBold
                                color: theme.foreground
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: backend.archiveBusy ? qsTr("Reading archive contents…")
                              : qsTr("%n files", "", sheet.info.fileCount || 0)
                                + (sheet.info.packedText ? " · " + sheet.info.packedText : "")
                                + (sheet.info.unpackedText ? " → " + sheet.info.unpackedText : "")
                                + (sheet.info.encrypted ? " · " + qsTr("Password protected") : "")
                        font.pixelSize: 11
                        color: Style.secondary
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 28
                    Layout.preferredHeight: 28
                    radius: Style.smallRadius
                    color: closeArchHover.containsMouse ? Style.hover : "transparent"
                    Glyph { anchors.centerIn: parent; name: "close"; size: 14; color: Style.secondary }
                    MouseArea { id: closeArchHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.closeAsked() }
                }
            }

            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // Filter bar + optional password row.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: Style.controlRadius
                    color: Style.control
                    border.width: 1
                    border.color: archSearch.activeFocus ? theme.accent : Style.border

                    Glyph {
                        id: asIcon
                        name: "search"
                        size: 13
                        anchors.left: parent.left; anchors.leftMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: Style.muted
                    }
                    TextField {
                        id: archSearch
                        anchors.left: asIcon.right; anchors.leftMargin: 7
                        anchors.right: parent.right; anchors.rightMargin: 9
                        anchors.verticalCenter: parent.verticalCenter
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        onTextEdited: sheet.filterText = text
                    }
                    Text {
                        anchors.left: asIcon.right; anchors.leftMargin: 7
                        anchors.verticalCenter: parent.verticalCenter
                        visible: archSearch.text === ""
                        text: qsTr("Filter files inside archive…")
                        font.pixelSize: 12
                        color: Style.muted
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: pwToggleTxt.implicitWidth + 18
                    radius: Style.controlRadius
                    color: sheet.showPasswordField || sheet.info.encrypted ? Style.accentSoft : Style.control
                    border.width: 1
                    border.color: sheet.showPasswordField || sheet.info.encrypted ? Style.accentHairline : Style.border

                    Text {
                        id: pwToggleTxt
                        anchors.centerIn: parent
                        text: qsTr("Password")
                        font.pixelSize: 11
                        color: theme.foreground
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            sheet.showPasswordField = !sheet.showPasswordField;
                            if (sheet.showPasswordField)
                                pwField.forceActiveFocus();
                        }
                    }
                }
            }

            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // Password input bar (shown if archive is encrypted or user toggles Password).
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: (sheet.showPasswordField || sheet.info.encrypted) ? 44 : 0
            visible: Layout.preferredHeight > 0

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    radius: Style.controlRadius
                    color: Style.control
                    border.width: 1
                    border.color: pwField.activeFocus ? theme.accent : Style.border

                    TextField {
                        id: pwField
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        echoMode: TextInput.Password
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        onAccepted: backend.inspectArchive(sheet.archivePath, text)
                    }
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        visible: pwField.text === ""
                        text: qsTr("Archive password")
                        font.pixelSize: 12
                        color: Style.muted
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: unlockTxt.implicitWidth + 18
                    radius: Style.controlRadius
                    color: Style.control
                    border.width: 1
                    border.color: Style.border
                    Text { id: unlockTxt; anchors.centerIn: parent; text: qsTr("Unlock"); font.pixelSize: 11; color: theme.foreground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.inspectArchive(sheet.archivePath, pwField.text) }
                }
            }

            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // Helpful 1-click install banner when unrar / 7zip is missing for RAR / 7Z / split archives.
        Rectangle {
            visible: !backend.archiveBusy && (sheet.info.missingTool || "") !== ""
            Layout.fillWidth: true
            Layout.preferredHeight: visible ? missCol.implicitHeight + 24 : 0
            color: Style.accentSoft

            ColumnLayout {
                id: missCol
                anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 14
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Install unrar and 7zip to browse and unpack RAR, multi-part RAR and 7Z archives.")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    wrapMode: Text.Wrap
                }
                RowLayout {
                    spacing: 8
                    Rectangle {
                        Layout.preferredHeight: 30; Layout.preferredWidth: instATxt.implicitWidth + 20; radius: Style.smallRadius
                        color: theme.accent
                        Text { id: instATxt; anchors.centerIn: parent; text: qsTr("Install unrar & 7zip in terminal"); font.pixelSize: 11; font.weight: Font.DemiBold; color: theme.accentForeground }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.installArchiveToolsInTerminal() }
                    }
                    Rectangle {
                        Layout.preferredHeight: 30; Layout.preferredWidth: retATxt.implicitWidth + 18; radius: Style.smallRadius
                        color: Style.control; border.width: 1; border.color: Style.border
                        Text { id: retATxt; anchors.centerIn: parent; text: qsTr("Retry"); font.pixelSize: 11; color: theme.foreground }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.inspectArchive(sheet.archivePath, pwField.text) }
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // File listing inside the archive.
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            ListView {
                id: entryList
                anchors.fill: parent
                topMargin: 6
                bottomMargin: 6
                clip: true
                spacing: 1
                model: sheet.filteredEntries
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: Item {
                    id: aRow
                    required property var modelData
                    width: entryList.width
                    height: 30

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: 12; anchors.rightMargin: 12
                        radius: Style.smallRadius
                        color: aHover.hovered ? Style.hover : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8; anchors.rightMargin: 10
                            spacing: 8

                            Glyph {
                                name: aRow.modelData.isDir ? "folder" : "documents"
                                size: 13
                                color: aRow.modelData.isDir ? theme.accent : Style.secondary
                            }
                            Text {
                                Layout.fillWidth: true
                                text: aRow.modelData.path
                                font.pixelSize: 11
                                color: theme.foreground
                                elide: Text.ElideMiddle
                            }
                            Text {
                                text: aRow.modelData.sizeText || ""
                                font.pixelSize: 10
                                font.family: "monospace"
                                color: Style.muted
                            }
                        }
                    }
                    HoverHandler { id: aHover }
                }
            }

            Text {
                anchors.centerIn: parent
                visible: !backend.archiveBusy && sheet.filteredEntries.length === 0
                text: sheet.info.encrypted ? qsTr("Enter the password to view files") : qsTr("No files to show")
                font.pixelSize: 12
                color: Style.muted
            }
        }

        // Footer: subfolder option + Extract CTA.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            color: Style.sunken

            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 10

                CheckBox {
                    checked: sheet.intoSubfolder
                    text: qsTr("Extract into “%1/”").arg(sheet.info.baseName || "folder")
                    font.pixelSize: 11
                    focusPolicy: Qt.NoFocus
                    onToggled: sheet.intoSubfolder = checked
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: cancelArchTxt.implicitWidth + 22
                    radius: Style.controlRadius
                    color: caHover.containsMouse ? Style.controlHover : Style.control
                    border.width: 1; border.color: Style.border
                    Text { id: cancelArchTxt; anchors.centerIn: parent; text: qsTr("Close"); font.pixelSize: 12; color: theme.foreground }
                    MouseArea { id: caHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sheet.closeAsked() }
                }

                Rectangle {
                    Layout.preferredHeight: 34
                    Layout.preferredWidth: extractBtnTxt.implicitWidth + 28
                    radius: Style.controlRadius
                    color: exHover.containsMouse ? Qt.lighter(theme.accent, 1.07) : theme.accent
                    Text { id: extractBtnTxt; anchors.centerIn: parent; text: qsTr("Extract"); font.pixelSize: 12; font.weight: Font.DemiBold; color: theme.accentForeground }
                    MouseArea {
                        id: exHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.extractArchiveWithOptions(sheet.archivePath, sheet.intoSubfolder, pwField.text);
                            sheet.closeAsked();
                        }
                    }
                }
            }
        }
    }
}
