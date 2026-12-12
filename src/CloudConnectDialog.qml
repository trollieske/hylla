import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

import "style"

// One-click Cloud Drive setup: browser OAuth sign-in for Google Drive, OneDrive,
// Dropbox, pCloud and Box, plus direct login for Nextcloud, Proton Drive and
// Mega — powered locally by rclone with zero external Hylla servers.
Item {
    id: cloudDlg

    property string selectedProvider: "drive"
    signal closeAsked()

    readonly property var providers: [
        { key: "drive",       label: "Google Drive",       mode: "oauth", hint: qsTr("Sign in with Google in your browser") },
        { key: "onedrive",    label: "OneDrive",           mode: "oauth", hint: qsTr("Sign in with Microsoft in your browser") },
        { key: "dropbox",     label: "Dropbox",            mode: "oauth", hint: qsTr("Sign in with Dropbox in your browser") },
        { key: "pcloud",      label: "pCloud",             mode: "oauth", hint: qsTr("Sign in with pCloud in your browser") },
        { key: "box",         label: "Box",                mode: "oauth", hint: qsTr("Sign in with Box in your browser") },
        { key: "webdav",      label: "Nextcloud / WebDAV", mode: "creds", hint: qsTr("Server URL, username and app password") },
        { key: "protondrive", label: "Proton Drive",       mode: "creds", hint: qsTr("Proton email, password and optional 2FA") },
        { key: "mega",        label: "Mega",               mode: "creds", hint: qsTr("Mega email and password") }
    ]

    readonly property var activeMeta: {
        for (let i = 0; i < providers.length; ++i)
            if (providers[i].key === selectedProvider)
                return providers[i];
        return providers[0];
    }

    function openFor(providerKey) {
        selectedProvider = providerKey && providerKey !== "" ? providerKey : "drive";
        nameField.text = activeMeta.label;
        urlField.text = "";
        userField.text = "";
        passField.text = "";
        otpField.text = "";
        backend.refreshNetwork();
    }

    function pickProvider(key) {
        selectedProvider = key;
        nameField.text = activeMeta.label;
    }

    function submit() {
        if (!backend.rcloneAvailable || backend.cloudAuthRunning)
            return;
        const label = nameField.text.trim() !== "" ? nameField.text.trim() : activeMeta.label;
        if (activeMeta.mode === "oauth") {
            backend.connectCloudOAuth(label, selectedProvider);
        } else {
            backend.connectCloudCredentials(label, selectedProvider, urlField.text, userField.text, passField.text, otpField.text);
        }
    }

    Connections {
        target: backend
        function onCloudAuthChanged() {
            // Close automatically once sign-in succeeds and starts mounting.
            if (!backend.cloudAuthRunning && backend.cloudAuthStatus === "" && backend.message.indexOf("Connected") >= 0)
                cloudDlg.closeAsked();
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Header
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 56

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 16
                spacing: 10

                Glyph { name: "cloud"; size: 17; color: theme.accent }
                Text {
                    text: qsTr("Add cloud drive")
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: theme.foreground
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: Style.smallRadius
                    color: clCloseH.containsMouse ? Style.hover : "transparent"
                    Glyph { anchors.centerIn: parent; name: "close"; size: 14; color: Style.secondary }
                    MouseArea {
                        id: clCloseH; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.cancelCloudAuth();
                            cloudDlg.closeAsked();
                        }
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }
        }

        // Body
        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: bodyCol.implicitHeight + 32
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            ColumnLayout {
                id: bodyCol
                x: 22
                y: 16
                width: parent.width - 44
                spacing: 14

                // Helpful 1-click install banner when rclone is not installed yet.
                Rectangle {
                    visible: !backend.rcloneAvailable
                    Layout.fillWidth: true
                    Layout.preferredHeight: installCol.implicitHeight + 22
                    radius: Style.controlRadius
                    color: Style.accentSoft
                    border.width: 1
                    border.color: Style.accentHairline

                    ColumnLayout {
                        id: installCol
                        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: qsTr("rclone is needed to sign in and mount cloud drives directly.")
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: theme.foreground
                            wrapMode: Text.Wrap
                        }
                        Text {
                            Layout.fillWidth: true
                            text: qsTr("It runs 100% locally — your tokens stay on this machine and never touch any Hylla server.")
                            font.pixelSize: 11
                            color: Style.secondary
                            wrapMode: Text.Wrap
                        }
                        RowLayout {
                            spacing: 8
                            Rectangle {
                                Layout.preferredHeight: 30; Layout.preferredWidth: instTxt.implicitWidth + 20; radius: Style.smallRadius
                                color: theme.accent
                                Text { id: instTxt; anchors.centerIn: parent; text: qsTr("Install rclone in terminal"); font.pixelSize: 11; font.weight: Font.DemiBold; color: theme.accentForeground }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.installRcloneInTerminal() }
                            }
                            Rectangle {
                                Layout.preferredHeight: 30; Layout.preferredWidth: chkTxt.implicitWidth + 18; radius: Style.smallRadius
                                color: Style.control; border.width: 1; border.color: Style.border
                                Text { id: chkTxt; anchors.centerIn: parent; text: qsTr("Check again"); font.pixelSize: 11; color: theme.foreground }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.checkRclone() }
                            }
                        }
                    }
                }

                // Provider selector grid
                Text {
                    text: qsTr("Choose a service")
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Style.muted
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: 2
                    rowSpacing: 6
                    columnSpacing: 8

                    Repeater {
                        model: cloudDlg.providers

                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: cloudDlg.selectedProvider === modelData.key
                            Layout.fillWidth: true
                            Layout.preferredHeight: 42
                            radius: Style.controlRadius
                            color: active ? Style.selection : (prH.containsMouse ? Style.hover : Style.panel)
                            border.width: 1
                            border.color: active ? theme.accent : Style.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12; anchors.rightMargin: 10
                                spacing: 8

                                Glyph {
                                    name: "cloud"
                                    size: 14
                                    color: active ? theme.accent : Style.secondary
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.label
                                    font.pixelSize: 12
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                    color: theme.foreground
                                    elide: Text.ElideRight
                                }
                                Text {
                                    visible: modelData.mode === "oauth"
                                    text: qsTr("Browser")
                                    font.pixelSize: 9
                                    color: active ? theme.accent : Style.muted
                                }
                            }
                            MouseArea {
                                id: prH
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: cloudDlg.pickProvider(modelData.key)
                                onDoubleClicked: {
                                    cloudDlg.pickProvider(modelData.key);
                                    if (modelData.mode === "oauth")
                                        cloudDlg.submit();
                                }
                            }
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: cloudDlg.activeMeta.hint
                    font.pixelSize: 11
                    color: Style.secondary
                    wrapMode: Text.Wrap
                }

                // Display name
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Text { text: qsTr("Name in sidebar"); font.pixelSize: 11; color: Style.muted }
                    Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: 34; radius: Style.controlRadius
                        color: Style.control; border.width: 1; border.color: nameField.activeFocus ? theme.accent : Style.border
                        TextField {
                            id: nameField
                            anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                            color: theme.foreground
                            font.pixelSize: 12
                            background: Item {}
                            padding: 0
                            verticalAlignment: TextInput.AlignVCenter
                            onAccepted: cloudDlg.submit()
                        }
                    }
                }

                // Credential inputs for WebDAV / Nextcloud / Proton / Mega
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: cloudDlg.activeMeta.mode === "creds"
                    spacing: 10

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: cloudDlg.selectedProvider === "webdav"
                        spacing: 4
                        Text { text: qsTr("WebDAV URL"); font.pixelSize: 11; color: Style.muted }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 34; radius: Style.controlRadius
                            color: Style.control; border.width: 1; border.color: urlField.activeFocus ? theme.accent : Style.border
                            TextField {
                                id: urlField
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                color: theme.foreground
                                font.pixelSize: 12
                                background: Item {}
                                padding: 0
                                verticalAlignment: TextInput.AlignVCenter
                            }
                            Text {
                                anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                visible: urlField.text === ""
                                text: "https://cloud.example.com/remote.php/dav/files/user/"
                                font.pixelSize: 11; color: Style.muted
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: qsTr("Email or username"); font.pixelSize: 11; color: Style.muted }
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 34; radius: Style.controlRadius
                                color: Style.control; border.width: 1; border.color: userField.activeFocus ? theme.accent : Style.border
                                TextField {
                                    id: userField
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                    color: theme.foreground
                                    font.pixelSize: 12
                                    background: Item {}
                                    padding: 0
                                    verticalAlignment: TextInput.AlignVCenter
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 4
                            Text { text: qsTr("Password"); font.pixelSize: 11; color: Style.muted }
                            Rectangle {
                                Layout.fillWidth: true; Layout.preferredHeight: 34; radius: Style.controlRadius
                                color: Style.control; border.width: 1; border.color: passField.activeFocus ? theme.accent : Style.border
                                TextField {
                                    id: passField
                                    anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                    echoMode: TextInput.Password
                                    color: theme.foreground
                                    font.pixelSize: 12
                                    background: Item {}
                                    padding: 0
                                    verticalAlignment: TextInput.AlignVCenter
                                    onAccepted: cloudDlg.submit()
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: cloudDlg.selectedProvider === "protondrive"
                        spacing: 4
                        Text { text: qsTr("2FA code (if enabled)"); font.pixelSize: 11; color: Style.muted }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 34; radius: Style.controlRadius
                            color: Style.control; border.width: 1; border.color: otpField.activeFocus ? theme.accent : Style.border
                            TextField {
                                id: otpField
                                anchors.fill: parent; anchors.leftMargin: 10; anchors.rightMargin: 10
                                color: theme.foreground
                                font.pixelSize: 12
                                background: Item {}
                                padding: 0
                                verticalAlignment: TextInput.AlignVCenter
                                onAccepted: cloudDlg.submit()
                            }
                        }
                    }
                }

                // Live OAuth / connection status line
                Text {
                    Layout.fillWidth: true
                    visible: backend.cloudAuthStatus !== ""
                    text: backend.cloudAuthStatus
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    color: backend.cloudAuthRunning ? theme.accent : Style.danger
                    wrapMode: Text.Wrap
                }
            }
        }

        // Footer
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 56
            color: Style.sunken
            Rectangle { anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 10

                Text {
                    Layout.fillWidth: true
                    text: qsTr("Local folders (Dropbox, Nextcloud, OneDrive…) are also auto-detected.")
                    font.pixelSize: 10
                    color: Style.muted
                    elide: Text.ElideRight
                }

                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: cclT.implicitWidth + 22; radius: Style.controlRadius
                    color: Style.control; border.width: 1; border.color: Style.border
                    Text { id: cclT; anchors.centerIn: parent; text: qsTr("Cancel"); font.pixelSize: 12; color: theme.foreground }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            backend.cancelCloudAuth();
                            cloudDlg.closeAsked();
                        }
                    }
                }

                Rectangle {
                    Layout.preferredHeight: 34; Layout.preferredWidth: goClT.implicitWidth + 28; radius: Style.controlRadius
                    color: backend.rcloneAvailable && !backend.cloudAuthRunning ? theme.accent : Style.control
                    opacity: backend.rcloneAvailable && !backend.cloudAuthRunning ? 1 : 0.5
                    Text {
                        id: goClT
                        anchors.centerIn: parent
                        text: backend.cloudAuthRunning ? qsTr("Waiting for browser…")
                            : cloudDlg.activeMeta.mode === "oauth" ? qsTr("Sign in in browser") : qsTr("Connect")
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: backend.rcloneAvailable && !backend.cloudAuthRunning ? theme.accentForeground : Style.muted
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: backend.rcloneAvailable && !backend.cloudAuthRunning
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cloudDlg.submit()
                    }
                }
            }
        }
    }
}
