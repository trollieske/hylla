import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

import "style"

// Apple System Settings-inspired preferences panel: General, Network & Cloud,
// Search & AI, and Library — all live-persisted and adapting cleanly to
// Omarchy's active theme and language.
Item {
    id: settingsView

    property int tabIndex: 0
    signal closeAsked()
    signal connectServerAsked()
    signal addCloudAsked(string providerKey)
    signal showWelcomeAsked()
    signal showShortcutsAsked()

    // Local draft state for the optional AI search assistant.
    property string aiProvider: assistant.provider
    property string aiModel: assistant.model
    property string aiEndpoint: assistant.endpoint

    function syncAssistantFields() {
        aiProvider = assistant.provider;
        aiModel = assistant.model;
        aiEndpoint = assistant.endpoint;
        aiKeyField.text = "";
    }

    component SettingRow: Item {
        id: sRow
        required property string title
        property string subtitle: ""
        default property alias control: controlSlot.data

        Layout.fillWidth: true
        implicitHeight: Math.max(46, textCol.implicitHeight + 16)

        RowLayout {
            anchors.fill: parent
            spacing: 12

            ColumnLayout {
                id: textCol
                Layout.fillWidth: true
                spacing: 2

                Text {
                    Layout.fillWidth: true
                    text: sRow.title
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: theme.foreground
                    elide: Text.ElideRight
                }
                Text {
                    Layout.fillWidth: true
                    visible: sRow.subtitle !== ""
                    text: sRow.subtitle
                    font.pixelSize: 10
                    color: Style.muted
                    wrapMode: Text.Wrap
                }
            }

            Row {
                id: controlSlot
                spacing: 6
                Layout.alignment: Qt.AlignVCenter
            }
        }

        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Style.hairline
            opacity: 0.7
        }
    }

    component ChoicePill: Rectangle {
        id: cPill
        required property string label
        required property bool selected
        signal clicked()

        width: cTxt.implicitWidth + 18
        height: 26
        radius: Style.smallRadius
        color: selected ? theme.accent : (cHover.containsMouse ? Style.controlHover : Style.control)
        border.width: selected ? 0 : 1
        border.color: Style.border
        Behavior on color { ColorAnimation { duration: 100 } }

        Text {
            id: cTxt
            anchors.centerIn: parent
            text: cPill.label
            font.pixelSize: 11
            font.weight: cPill.selected ? Font.DemiBold : Font.Medium
            color: cPill.selected ? theme.accentForeground : theme.foreground
        }
        MouseArea {
            id: cHover
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: cPill.clicked()
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // ----------------------------------------------------- left rail
        Rectangle {
            Layout.preferredWidth: 192
            Layout.fillHeight: true
            color: Style.sunken

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: 10
                    Layout.leftMargin: 6
                    spacing: 8

                    Glyph { name: "settings"; size: 16; color: theme.accent }
                    Text {
                        text: qsTr("Settings")
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                }

                Repeater {
                    model: [
                        { icon: "columns", label: qsTr("General") },
                        { icon: "network", label: qsTr("Network & Cloud") },
                        { icon: "sparkle", label: qsTr("Search & AI") },
                        { icon: "list", label: qsTr("Sidebar") },
                        { icon: "storage", label: qsTr("Library") }
                    ]

                    delegate: Rectangle {
                        id: navPill
                        required property var modelData
                        required property int index

                        readonly property bool active: settingsView.tabIndex === navPill.index

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: Style.controlRadius
                        color: active ? Style.selection
                             : navMouse.containsMouse ? Style.hover : "transparent"
                        Behavior on color { ColorAnimation { duration: 100 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 9

                            Glyph {
                                name: navPill.modelData.icon
                                size: 15
                                color: navPill.active ? theme.accent : Style.secondary
                            }
                            Text {
                                Layout.fillWidth: true
                                text: navPill.modelData.label
                                font.pixelSize: 12
                                font.weight: navPill.active ? Font.DemiBold : Font.Medium
                                color: navPill.active ? theme.foreground : Style.secondary
                                elide: Text.ElideRight
                            }
                        }

                        MouseArea {
                            id: navMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsView.tabIndex = navPill.index
                        }
                    }
                }

                Item { Layout.fillHeight: true }

                Text {
                    Layout.leftMargin: 8
                    text: "Hylla"
                    font.pixelSize: 10
                    color: Style.muted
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

        // ----------------------------------------------------- right content
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Top bar with section title + close button.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 50

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 22
                    anchors.rightMargin: 16

                    Text {
                        text: settingsView.tabIndex === 0 ? qsTr("General")
                            : settingsView.tabIndex === 1 ? qsTr("Network, Tailnet & Cloud")
                            : settingsView.tabIndex === 2 ? qsTr("Search & AI")
                            : settingsView.tabIndex === 3 ? qsTr("Sidebar")
                            : qsTr("Library")
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: theme.foreground
                    }
                    Item { Layout.fillWidth: true }
                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: Style.smallRadius
                        color: closeSetHover.containsMouse ? Style.hover : "transparent"

                        Glyph {
                            anchors.centerIn: parent
                            name: "close"
                            size: 14
                            color: Style.secondary
                        }
                        MouseArea {
                            id: closeSetHover
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: settingsView.closeAsked()
                        }
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: 1
                    color: Style.hairline
                }
            }

            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: settingsView.tabIndex

                // ------------------------------------------ Tab 0: General
                Flickable {
                    clip: true
                    contentHeight: generalCol.implicitHeight + 36
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: generalCol
                        x: 22
                        y: 14
                        width: parent.width - 44
                        spacing: 4

                        SettingRow {
                            title: qsTr("Default view")
                            subtitle: qsTr("How folders and shelves open by default")
                            ChoicePill { label: qsTr("Columns"); selected: backend.layout === "columns"; onClicked: backend.setLayout("columns") }
                            ChoicePill { label: qsTr("Grid"); selected: backend.layout === "grid"; onClicked: backend.setLayout("grid") }
                            ChoicePill { label: qsTr("List"); selected: backend.layout === "list"; onClicked: backend.setLayout("list") }
                        }

                        SettingRow {
                            title: qsTr("Sort files by")
                            subtitle: qsTr("Applied across shelves and folders")
                            ChoicePill { label: qsTr("Date"); selected: backend.sortKey === "date"; onClicked: backend.setSort("date") }
                            ChoicePill { label: qsTr("Name"); selected: backend.sortKey === "name"; onClicked: backend.setSort("name") }
                            ChoicePill { label: qsTr("Size"); selected: backend.sortKey === "size"; onClicked: backend.setSort("size") }
                            ChoicePill { label: qsTr("Kind"); selected: backend.sortKey === "kind"; onClicked: backend.setSort("kind") }
                        }

                        SettingRow {
                            title: qsTr("Grid card size")
                            subtitle: backend.cardSize + " px"
                            Slider {
                                width: 150
                                from: 140
                                to: 340
                                stepSize: 10
                                value: backend.cardSize
                                onMoved: backend.setCardSize(Math.round(value))
                            }
                        }

                        SettingRow {
                            title: qsTr("Show hidden files")
                            subtitle: qsTr("Display dotfiles and hidden folders (Ctrl+H)")
                            Switch {
                                checked: backend.showHidden
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setShowHidden(checked)
                            }
                        }

                        SettingRow {
                            title: qsTr("Show Inspector panel")
                            subtitle: qsTr("Preview & quick actions sidebar on the right (I)")
                            Switch {
                                checked: backend.inspector
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setInspector(checked)
                            }
                        }

                        SettingRow {
                            title: qsTr("Show bottom Path Bar")
                            subtitle: qsTr("Clickable folder trail & status bar at the bottom (Ctrl+L to edit)")
                            Switch {
                                checked: backend.showPathBar
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setShowPathBar(checked)
                            }
                        }

                        SettingRow {
                            title: qsTr("Spring-loaded folders")
                            subtitle: qsTr("Hovering a dragged file over a folder opens it automatically")
                            Switch {
                                checked: backend.springLoaded
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setSpringLoaded(checked)
                            }
                        }

                        SettingRow {
                            title: qsTr("Show item counts in sidebar")
                            subtitle: qsTr("Display file counts beside shelves and tools")
                            Switch {
                                checked: backend.showSidebarCounts
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setShowSidebarCounts(checked)
                            }
                        }

                        SettingRow {
                            title: qsTr("Hollywood Mode")
                            subtitle: qsTr("Over-the-top movie-hacker scanlines, Matrix rain, neon telemetry & ACCESS GRANTED flashes (Ctrl+Shift+H)")
                            Switch {
                                checked: backend.hollywoodMode
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setHollywoodMode(checked)
                            }
                        }

                        SettingRow {
                            visible: backend.hollywoodMode
                            title: qsTr("Hollywood sound effects")
                            subtitle: qsTr("Synthesized retro terminal chirps and ACCESS GRANTED chimes via PipeWire")
                            Switch {
                                checked: backend.hollywoodSound
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setHollywoodSound(checked)
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 14
                            spacing: 10

                            ChoicePill {
                                label: qsTr("Show the welcome again")
                                selected: false
                                onClicked: {
                                    settingsView.closeAsked();
                                    settingsView.showWelcomeAsked();
                                }
                            }
                            ChoicePill {
                                label: qsTr("Shortcuts")
                                selected: false
                                onClicked: {
                                    settingsView.closeAsked();
                                    settingsView.showShortcutsAsked();
                                }
                            }
                        }
                    }
                }

                // ---------------------------------- Tab 1: Network & Cloud
                Flickable {
                    clip: true
                    contentHeight: netCol.implicitHeight + 36
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: netCol
                        x: 22
                        y: 14
                        width: parent.width - 44
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: qsTr("Optional integrations — enable only what you use; they appear in the sidebar once turned on.")
                            font.pixelSize: 11
                            color: Style.secondary
                            wrapMode: Text.Wrap
                            Layout.bottomMargin: 6
                        }

                        SettingRow {
                            title: qsTr("Network folders")
                            subtitle: qsTr("SMB / Windows shares, SFTP, WebDAV and FTP via GVfs")
                            Switch {
                                checked: backend.networkEnabled
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setNetworkEnabled(checked)
                            }
                        }

                        SettingRow {
                            title: qsTr("Tailnet (Tailscale)")
                            subtitle: qsTr("Browse online machines on your Tailnet over SFTP")
                            Switch {
                                checked: backend.tailnetEnabled
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setTailnetEnabled(checked)
                            }
                        }

                        SettingRow {
                            visible: backend.tailnetEnabled
                            title: qsTr("Hide offline Tailnet devices")
                            subtitle: qsTr("Keep the sidebar clean by showing only online Tailnet machines")
                            Switch {
                                checked: backend.hideOfflineTailnet
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setHideOfflineTailnet(checked)
                            }
                        }

                        SettingRow {
                            title: qsTr("Cloud storage")
                            subtitle: qsTr("Sign in in browser (Google Drive, OneDrive, Dropbox, pCloud, Box) or auto-detect local folders")
                            Switch {
                                checked: backend.cloudEnabled
                                focusPolicy: Qt.NoFocus
                                onToggled: backend.setCloudEnabled(checked)
                            }
                        }

                        Flow {
                            Layout.fillWidth: true
                            Layout.topMargin: 8
                            spacing: 6

                            Repeater {
                                model: ["Dropbox", "Nextcloud", "OneDrive", "Google Drive", "Proton Drive", "iCloud", "pCloud", "Syncthing", "rclone", "Tailscale", "SMB", "SFTP", "WebDAV", "FTP"]
                                delegate: Rectangle {
                                    required property string modelData
                                    height: 22
                                    width: spTxt.implicitWidth + 14
                                    radius: Style.chipRadius
                                    color: Style.control
                                    border.width: 1
                                    border.color: Style.hairline
                                    Text {
                                        id: spTxt
                                        anchors.centerIn: parent
                                        text: modelData
                                        font.pixelSize: 10
                                        color: Style.secondary
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 10
                            spacing: 8

                            ChoicePill {
                                label: qsTr("Add cloud drive…")
                                selected: true
                                onClicked: {
                                    settingsView.closeAsked();
                                    settingsView.addCloudAsked("drive");
                                }
                            }
                            ChoicePill {
                                label: qsTr("Connect to server…")
                                selected: false
                                onClicked: {
                                    settingsView.closeAsked();
                                    settingsView.connectServerAsked();
                                }
                            }
                            ChoicePill {
                                visible: backend.networkEnabled || backend.tailnetEnabled || backend.cloudEnabled
                                label: qsTr("Refresh")
                                selected: false
                                onClicked: backend.refreshNetwork()
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                visible: backend.networkEnabled || backend.tailnetEnabled || backend.cloudEnabled
                                text: backend.networkBusy ? qsTr("Checking network & cloud…")
                                      : qsTr("%1 shares · %2 Tailnet peers · %3 cloud")
                                          .arg(backend.networkLocations.length)
                                          .arg(backend.tailnetPeers.length)
                                          .arg(backend.cloudServices.length)
                                font.pixelSize: 10
                                color: Style.muted
                            }
                        }
                    }
                }

                // -------------------------------------- Tab 2: Search & AI
                Flickable {
                    clip: true
                    contentHeight: searchCol.implicitHeight + 36
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: searchCol
                        x: 22
                        y: 14
                        width: parent.width - 44
                        spacing: 10

                        SettingRow {
                            title: qsTr("Folder search scope")
                            subtitle: qsTr("Whether searching inside a folder stays in that folder or checks the whole library")
                            ChoicePill { label: qsTr("This folder"); selected: !backend.searchEverywhere; onClicked: backend.setSearchEverywhere(false) }
                            ChoicePill { label: qsTr("Everywhere"); selected: backend.searchEverywhere; onClicked: backend.setSearchEverywhere(true) }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.topMargin: 6
                            text: qsTr("The search grammar reads most sentences on its own. A model can read the rest — it is given the words you type and nothing else: no file names, no paths, no text from any file.")
                            wrapMode: Text.Wrap
                            font.pixelSize: 11
                            color: Style.secondary
                        }

                        SettingRow {
                            title: qsTr("Reads with")
                            ChoicePill { label: qsTr("Off"); selected: settingsView.aiProvider === "off"; onClicked: settingsView.aiProvider = "off" }
                            ChoicePill { label: "OpenRouter"; selected: settingsView.aiProvider === "openrouter"; onClicked: settingsView.aiProvider = "openrouter" }
                            ChoicePill { label: qsTr("Local"); selected: settingsView.aiProvider === "local"; onClicked: settingsView.aiProvider = "local" }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: settingsView.aiProvider !== "off"
                            spacing: 4

                            Text { text: qsTr("Model"); font.pixelSize: 11; color: Style.muted }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Style.controlRadius
                                color: Style.control
                                border.width: 1
                                border.color: aiModelField.activeFocus ? theme.accent : Style.border

                                TextField {
                                    id: aiModelField
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    text: settingsView.aiModel
                                    color: theme.foreground
                                    font.pixelSize: 12
                                    background: Item {}
                                    padding: 0
                                    verticalAlignment: TextInput.AlignVCenter
                                    onTextEdited: settingsView.aiModel = text
                                }
                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                    visible: aiModelField.text === ""
                                    text: settingsView.aiProvider === "local" ? "llama3.1" : "openai/gpt-4o-mini"
                                    font.pixelSize: 12; color: Style.muted
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: settingsView.aiProvider === "openrouter"
                            spacing: 4

                            Text { text: qsTr("Key"); font.pixelSize: 11; color: Style.muted }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Style.controlRadius
                                color: Style.control
                                border.width: 1
                                border.color: aiKeyField.activeFocus ? theme.accent : Style.border

                                TextField {
                                    id: aiKeyField
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    echoMode: TextInput.Password
                                    color: theme.foreground
                                    font.pixelSize: 12
                                    background: Item {}
                                    padding: 0
                                    verticalAlignment: TextInput.AlignVCenter
                                }
                                Text {
                                    anchors.left: parent.left; anchors.leftMargin: 10; anchors.verticalCenter: parent.verticalCenter
                                    visible: aiKeyField.text === ""
                                    text: assistant.hasApiKey ? qsTr("A key is saved") : qsTr("Paste the key")
                                    font.pixelSize: 12; color: Style.muted
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            visible: settingsView.aiProvider === "local"
                            spacing: 4

                            Text { text: qsTr("Address"); font.pixelSize: 11; color: Style.muted }
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: Style.controlRadius
                                color: Style.control
                                border.width: 1
                                border.color: aiEndpointField.activeFocus ? theme.accent : Style.border

                                TextField {
                                    id: aiEndpointField
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    text: settingsView.aiEndpoint
                                    color: theme.foreground
                                    font.pixelSize: 12
                                    background: Item {}
                                    padding: 0
                                    verticalAlignment: TextInput.AlignVCenter
                                    onTextEdited: settingsView.aiEndpoint = text
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 6

                            Text {
                                Layout.fillWidth: true
                                visible: settingsView.aiProvider !== "off"
                                text: qsTr("The key is kept in this app's settings file, in your home directory, readable by you alone.")
                                wrapMode: Text.Wrap
                                font.pixelSize: 10
                                color: Style.muted
                            }

                            ChoicePill {
                                label: qsTr("Save")
                                selected: true
                                onClicked: {
                                    assistant.setProvider(settingsView.aiProvider);
                                    assistant.setModel(settingsView.aiModel);
                                    if (settingsView.aiProvider === "local")
                                        assistant.setEndpoint(settingsView.aiEndpoint);
                                    if (aiKeyField.text !== "")
                                        assistant.setApiKey(aiKeyField.text);
                                    backend.showMessage(qsTr("Settings saved"));
                                }
                            }
                        }
                    }
                }

                // ------------------------------------------ Tab 3: Sidebar
                Flickable {
                    clip: true
                    contentHeight: sbCol.implicitHeight + 36
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: sbCol
                        x: 22
                        y: 14
                        width: parent.width - 44
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            text: qsTr("Choose the order and visibility of sections in your sidebar. Changes apply immediately.")
                            font.pixelSize: 11
                            color: Style.secondary
                            wrapMode: Text.Wrap
                            Layout.bottomMargin: 6
                        }

                        Repeater {
                            model: backend.sidebarOrder

                            delegate: Item {
                                id: ordRow
                                required property string modelData
                                required property int index
                                Layout.fillWidth: true
                                implicitHeight: 44

                                readonly property string labelText: modelData === "favorites" ? qsTr("Favorites")
                                    : modelData === "network" ? qsTr("Network & Cloud")
                                    : modelData === "library" ? qsTr("Library")
                                    : modelData === "tools" ? qsTr("Tools")
                                    : modelData === "workspaces" ? qsTr("Workspaces")
                                    : qsTr("Saved searches")
                                readonly property bool isShown: backend.hiddenSidebarSections.indexOf(modelData) < 0

                                RowLayout {
                                    anchors.fill: parent
                                    spacing: 8

                                    Text {
                                        Layout.fillWidth: true
                                        text: ordRow.labelText
                                        font.pixelSize: 12
                                        font.weight: Font.Medium
                                        color: ordRow.isShown ? theme.foreground : Style.muted
                                    }

                                    ChoicePill {
                                        label: "↑"
                                        selected: false
                                        opacity: ordRow.index > 0 ? 1 : 0.35
                                        onClicked: if (ordRow.index > 0) backend.moveSidebarSection(ordRow.index, ordRow.index - 1)
                                    }
                                    ChoicePill {
                                        label: "↓"
                                        selected: false
                                        opacity: ordRow.index < backend.sidebarOrder.length - 1 ? 1 : 0.35
                                        onClicked: if (ordRow.index < backend.sidebarOrder.length - 1) backend.moveSidebarSection(ordRow.index, ordRow.index + 1)
                                    }
                                    Switch {
                                        checked: ordRow.isShown
                                        focusPolicy: Qt.NoFocus
                                        onToggled: backend.toggleSidebarSection(ordRow.modelData)
                                    }
                                }

                                Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; height: 1; color: Style.hairline; opacity: 0.7 }
                            }
                        }

                        RowLayout {
                            Layout.topMargin: 10
                            ChoicePill {
                                label: qsTr("Reset order")
                                selected: false
                                onClicked: backend.resetSidebarOrder()
                            }
                        }
                    }
                }

                // ------------------------------------------ Tab 4: Library
                Flickable {
                    clip: true
                    contentHeight: libCol.implicitHeight + 36
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    ColumnLayout {
                        id: libCol
                        x: 22
                        y: 14
                        width: parent.width - 44
                        spacing: 12

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: libInfoCol.implicitHeight + 24
                            radius: Style.radius
                            color: Style.panel
                            border.width: 1
                            border.color: Style.border

                            ColumnLayout {
                                id: libInfoCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 6

                                Text {
                                    text: qsTr("Indexed folders")
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: theme.foreground
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: backend.libraryRootsText()
                                    font.pixelSize: 11
                                    color: Style.secondary
                                    wrapMode: Text.Wrap
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("Everything is indexed locally on this machine. Pin any folder to Favorites to include it in the library.")
                                    font.pixelSize: 10
                                    color: Style.muted
                                    wrapMode: Text.Wrap
                                }
                            }
                        }

                        RowLayout {
                            spacing: 10
                            ChoicePill {
                                label: qsTr("Rescan library")
                                selected: true
                                onClicked: {
                                    backend.refresh();
                                    backend.showMessage(qsTr("Rescanning library…"));
                                }
                            }
                            ChoicePill {
                                label: qsTr("Scan duplicates")
                                selected: false
                                onClicked: {
                                    settingsView.closeAsked();
                                    backend.setSection("duplicates");
                                }
                            }
                        }

                        // Warm thank-you & feedback card.
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.topMargin: 8
                            Layout.preferredHeight: thanksCol.implicitHeight + 24
                            radius: Style.radius
                            color: Style.panel
                            border.width: 1
                            border.color: Style.border

                            ColumnLayout {
                                id: thanksCol
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 14
                                spacing: 6

                                Text {
                                    text: qsTr("Thank you for using Hylla")
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: theme.foreground
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: qsTr("Enjoying Hylla? Ideas, feedback and kind words are always welcome — click below to copy the address.")
                                    font.pixelSize: 11
                                    color: Style.secondary
                                    wrapMode: Text.Wrap
                                }
                                Rectangle {
                                    Layout.topMargin: 2
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: mailRow.implicitWidth + 18
                                    radius: Style.controlRadius
                                    color: mailHover.containsMouse ? Style.controlHover : Style.control
                                    border.width: 1
                                    border.color: Style.accentHairline

                                    Row {
                                        id: mailRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Glyph { anchors.verticalCenter: parent.verticalCenter; name: "copy"; size: 12; color: theme.accent }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "tomerik@larsendatasupport.no"
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                            color: theme.accent
                                        }
                                    }
                                    MouseArea {
                                        id: mailHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: backend.copyEmail("tomerik@larsendatasupport.no")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
