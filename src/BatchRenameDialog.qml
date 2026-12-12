import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// Batch Rename sheet (F2 with 2+ selected files, or Command Palette):
// Replace (plain or regex), Prefix/Suffix, or Number Sequence with a live
// before -> after preview and clash protection.
Item {
    id: batch

    property var targetPaths: []
    property string mode: "replace" // "replace", "affix", "sequence"
    property bool useRegex: false
    property int startNum: 1
    property int padWidth: 3
    property var previewRows: []
    signal closeAsked()

    function load(paths) {
        targetPaths = paths || [];
        mode = "replace";
        useRegex = false;
        fieldA.text = "";
        fieldB.text = "";
        startNum = 1;
        padWidth = 3;
        refreshPreview();
        fieldA.forceActiveFocus();
    }

    function refreshPreview() {
        previewRows = backend.previewBatchRename(targetPaths, mode, fieldA.text, fieldB.text, startNum, padWidth, useRegex);
    }

    readonly property int readyCount: {
        let n = 0;
        for (let i = 0; i < previewRows.length; ++i)
            if (previewRows[i].changed)
                ++n;
        return n;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Header
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 54

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 16
                spacing: 10

                Text {
                    text: qsTr("Batch rename") + " · " + qsTr("%n files", "", batch.targetPaths.length)
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: theme.foreground
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: Style.smallRadius
                    color: closeBrHover.containsMouse ? Style.hover : "transparent"
                    Glyph { anchors.centerIn: parent; name: "close"; size: 14; color: Style.secondary }
                    MouseArea { id: closeBrHover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: batch.closeAsked() }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // Mode selector + inputs
        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: 18
            spacing: 12

            RowLayout {
                spacing: 6
                Repeater {
                    model: [
                        { key: "replace", label: qsTr("Find & replace") },
                        { key: "affix", label: qsTr("Prefix & suffix") },
                        { key: "sequence", label: qsTr("Number sequence") }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool active: batch.mode === modelData.key
                        height: 28
                        width: mTxt.implicitWidth + 20
                        radius: Style.smallRadius
                        color: active ? theme.accent : Style.control
                        border.width: active ? 0 : 1
                        border.color: Style.border
                        Text {
                            id: mTxt; anchors.centerIn: parent; text: modelData.label
                            font.pixelSize: 11; font.weight: active ? Font.DemiBold : Font.Medium
                            color: active ? theme.accentForeground : theme.foreground
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                batch.mode = modelData.key;
                                if (batch.mode === "sequence" && fieldB.text === "")
                                    fieldB.text = "_";
                                batch.refreshPreview();
                            }
                        }
                    }
                }
                Item { Layout.fillWidth: true }
                CheckBox {
                    visible: batch.mode === "replace"
                    checked: batch.useRegex
                    text: "Regex"
                    font.pixelSize: 11
                    focusPolicy: Qt.NoFocus
                    onToggled: { batch.useRegex = checked; batch.refreshPreview(); }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 34; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: fieldA.activeFocus ? theme.accent : Style.border
                    TextField {
                        id: fieldA
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        onTextEdited: batch.refreshPreview()
                    }
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        visible: fieldA.text === ""
                        text: batch.mode === "replace" ? qsTr("Find text") : batch.mode === "affix" ? qsTr("Prefix") : qsTr("Base name (e.g. Photo)")
                        font.pixelSize: 12; color: Style.muted
                    }
                }

                Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 34; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: fieldB.activeFocus ? theme.accent : Style.border
                    TextField {
                        id: fieldB
                        anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                        color: theme.foreground
                        font.pixelSize: 12
                        background: Item {}
                        padding: 0
                        verticalAlignment: TextInput.AlignVCenter
                        onTextEdited: batch.refreshPreview()
                    }
                    Text {
                        anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                        visible: fieldB.text === ""
                        text: batch.mode === "replace" ? qsTr("Replace with") : batch.mode === "affix" ? qsTr("Suffix (before extension)") : qsTr("Separator (e.g. _)")
                        font.pixelSize: 12; color: Style.muted
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Style.hairline }

        // Live Before -> After preview list
        ListView {
            id: previewList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            topMargin: 6
            bottomMargin: 6
            spacing: 2
            model: batch.previewRows
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Item {
                required property var modelData
                width: previewList.width
                height: 28

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 20
                    spacing: 10

                    Text {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: modelData.oldName
                        font.pixelSize: 11
                        color: Style.muted
                        elide: Text.ElideMiddle
                    }
                    Text { text: "→"; font.pixelSize: 11; color: Style.muted }
                    Text {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: modelData.newName
                        font.pixelSize: 11
                        font.weight: modelData.changed ? Font.DemiBold : Font.Normal
                        color: modelData.clash ? Style.danger : modelData.changed ? theme.accent : Style.secondary
                        elide: Text.ElideMiddle
                    }
                }
            }
        }

        // Footer
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 54
            color: Style.sunken
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 10

                Text {
                    text: qsTr("%n ready to rename", "", batch.readyCount)
                    font.pixelSize: 11
                    color: Style.secondary
                }
                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredHeight: 32; Layout.preferredWidth: cBrTxt.implicitWidth + 22; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: Style.border
                    Text { id: cBrTxt; anchors.centerIn: parent; text: qsTr("Cancel"); font.pixelSize: 12; color: theme.foreground }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: batch.closeAsked() }
                }

                Rectangle {
                    Layout.preferredHeight: 32; Layout.preferredWidth: aBrTxt.implicitWidth + 28; radius: Style.controlRadius
                    color: batch.readyCount > 0 ? theme.accent : Style.control
                    opacity: batch.readyCount > 0 ? 1 : 0.55
                    Text { id: aBrTxt; anchors.centerIn: parent; text: qsTr("Rename"); font.pixelSize: 12; font.weight: Font.DemiBold; color: batch.readyCount > 0 ? theme.accentForeground : Style.muted }
                    MouseArea {
                        anchors.fill: parent
                        enabled: batch.readyCount > 0
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.applyBatchRename(batch.targetPaths, batch.mode, fieldA.text, fieldB.text, batch.startNum, batch.padWidth, batch.useRegex);
                            batch.closeAsked();
                        }
                    }
                }
            }
        }
    }
}
