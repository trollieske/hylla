import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// Compact Open / Save File Chooser window (`hylla --chooser` / `--chooser-save`),
// ready for xdg-desktop-portal integration or shell scripts. Prints the picked
// path to stdout and exits 0, or exits 1 on cancel.
ApplicationWindow {
    id: chooser
    width: 860
    height: 580
    minimumWidth: 560
    minimumHeight: 400
    visible: true
    title: chooserSaveMode ? qsTr("Save file") : qsTr("Choose a file")
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    function confirmChoice() {
        let out = "";
        if (chooserSaveMode) {
            const name = saveNameField.text.trim();
            if (name === "")
                return;
            const folder = backend.section === "folder" && backend.folder !== "" ? backend.folder : backend.homePath;
            out = folder + "/" + name;
        } else {
            out = (backend.current && backend.current.path) ? String(backend.current.path) : "";
            if (out === "")
                return;
        }
        backend.finishChooser(out);
    }

    Component.onCompleted: {
        if (backend.section !== "folder")
            backend.navigate(backend.homePath);
        if (chooserSaveMode) {
            saveNameField.text = chooserDefaultName;
            saveNameField.forceActiveFocus();
            saveNameField.selectAll();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: chooser.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Top bar: Back, Up, current folder, search
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 50
            color: Style.sunken

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: Style.smallRadius
                    color: bkH.hovered ? Style.hover : "transparent"
                    Glyph { anchors.centerIn: parent; name: "back"; size: 15; color: theme.foreground }
                    HoverHandler { id: bkH }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.goUp() }
                }

                Text {
                    Layout.fillWidth: true
                    text: backend.folder !== "" ? backend.folder : backend.homePath
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: theme.foreground
                    elide: Text.ElideMiddle
                }

                Rectangle {
                    Layout.preferredWidth: 200; Layout.preferredHeight: 30; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: cSearch.activeFocus ? theme.accent : Style.border
                    TextField {
                        id: cSearch
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        onTextEdited: backend.setQuery(text)
                    }
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        visible: cSearch.text === ""
                        text: qsTr("Filter…")
                        font.pixelSize: 12; color: Style.muted
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // File list
        ListView {
            id: cList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            topMargin: 6
            bottomMargin: 6
            spacing: 2
            model: backend.files
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Item {
                id: cRow
                required property int entryRow
                required property string name
                required property string path
                required property string sizeText
                required property bool isDir
                required property string preview

                readonly property bool selected: cRow.entryRow === backend.selectedIndex
                width: cList.width
                height: 36

                Rectangle {
                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; radius: Style.smallRadius
                    color: cRow.selected ? theme.accent : cHover.hovered ? Style.hover : "transparent"

                    RowLayout {
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10; spacing: 10
                        Glyph {
                            name: cRow.isDir ? "folder" : cRow.preview === "image" ? "images" : "documents"
                            size: 14
                            color: cRow.selected ? theme.accentForeground : (cRow.isDir ? theme.accent : Style.secondary)
                        }
                        Text {
                            Layout.fillWidth: true; text: cRow.name; font.pixelSize: 12
                            font.weight: cRow.selected ? Font.DemiBold : Font.Normal
                            color: cRow.selected ? theme.accentForeground : theme.foreground
                            elide: Text.ElideMiddle
                        }
                        Text {
                            text: cRow.sizeText; font.pixelSize: 10; font.family: "monospace"
                            color: cRow.selected ? theme.accentForeground : Style.muted
                        }
                    }
                }
                HoverHandler { id: cHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        backend.select(cRow.entryRow);
                        if (chooserSaveMode && !cRow.isDir)
                            saveNameField.text = cRow.name;
                    }
                    onDoubleClicked: {
                        if (cRow.isDir)
                            backend.navigate(cRow.path);
                        else
                            chooser.confirmChoice();
                    }
                }
            }
        }

        // Bottom bar: optional save name + Cancel / Open or Save
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            color: Style.sunken
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                spacing: 10

                Rectangle {
                    visible: chooserSaveMode
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    radius: Style.controlRadius
                    color: Style.control
                    border.width: 1
                    border.color: saveNameField.activeFocus ? theme.accent : Style.border

                    TextField {
                        id: saveNameField
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        onAccepted: chooser.confirmChoice()
                    }
                }

                Item { Layout.fillWidth: !chooserSaveMode }

                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: ccTxt.implicitWidth + 24; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: Style.border
                    Text { id: ccTxt; anchors.centerIn: parent; text: qsTr("Cancel"); font.pixelSize: 12; color: theme.foreground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.cancelChooser() }
                }

                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: okCTxt.implicitWidth + 28; radius: Style.controlRadius
                    color: theme.accent
                    Text { id: okCTxt; anchors.centerIn: parent; text: chooserSaveMode ? qsTr("Save") : qsTr("Open"); font.pixelSize: 12; font.weight: Font.DemiBold; color: theme.accentForeground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: chooser.confirmChoice() }
                }
            }
        }
    }

    Shortcut { sequence: "Escape"; onActivated: backend.cancelChooser() }
    Shortcut { sequence: "Return"; onActivated: chooser.confirmChoice() }
}
