import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// "Connect to Server": smb://, sftp://, ftp://, dav(s):// — opens the location
// in Thunar, which asks for the password (and can save it in the keyring).
// Recent servers are remembered in Settings.
Scope {
    id: root
    property var theme
    required property var settings
    property bool open: false

    function show(url) {
        field.text = url || "";
        error = "";
        open = true;
        field.forceActiveFocus();
        field.selectAll();
    }
    function close() { open = false; }

    property string error: ""
    function normalise(u) {
        u = u.trim();
        if (!u) return "";
        if (u.startsWith("\\\\")) u = "smb:" + u.replace(/\\/g, "/");            // \\host\share (Windows style)
        if (!/^[a-z]+:\/\//i.test(u)) u = "smb://" + u;                          // bare host -> SMB
        u = u.replace(/^ssh:\/\//i, "sftp://").replace(/^webdav:\/\//i, "dav://").replace(/^webdavs:\/\//i, "davs://");
        return /^(smb|sftp|ftp|dav|davs|nfs|afp):\/\/[^\s]+$/i.test(u) ? u : "";
    }
    function connect(u) {
        const url = normalise(u);
        if (!url) { error = "Use an address like smb://nas.local/share or sftp://server"; return; }
        settings.servers = [url].concat(settings.servers.filter(s => s !== url)).slice(0, 8);
        Quickshell.execDetached(["thunar", url]);
        close();
    }

    PanelWindow {
        screen: Quickshell.screens[0]
        visible: root.open
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "myshell-connect"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        BackgroundEffect.blurRegion: Region { item: card; radius: 22 }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: 0.3
            TapHandler { onTapped: root.close() }
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: 460
            height: col.implicitHeight + 40
            radius: 22
            color: root.theme.glassSolid
            border.color: root.theme.glassBorder
            border.width: 1
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

            Column {
                id: col
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
                spacing: 12

                Row {
                    spacing: 10
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "dns"
                        color: root.theme.accent
                        font { family: root.theme.iconFont; pixelSize: 24 }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Connect to Server"
                        color: root.theme.text
                        font { family: root.theme.font; pixelSize: 17; weight: Font.DemiBold }
                    }
                }

                Rectangle {
                    width: parent.width; height: 42; radius: 12
                    color: Qt.rgba(1, 1, 1, 0.08)
                    border.color: root.error ? Qt.rgba(1, 0.45, 0.45, 0.6) : Qt.rgba(1, 1, 1, 0.16)
                    Text {
                        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        visible: field.text === ""
                        text: "smb://nas.local/share   ·   sftp://server"
                        color: root.theme.textDim
                        font: field.font
                    }
                    TextInput {
                        id: field
                        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.theme.text
                        font { family: root.theme.font; pixelSize: 14 }
                        selectByMouse: true
                        onTextChanged: root.error = ""
                        onAccepted: root.connect(text)
                        Keys.onEscapePressed: root.close()
                    }
                }
                Text {
                    visible: root.error !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: root.error
                    color: "#ffb3b3"
                    font { family: root.theme.font; pixelSize: 12 }
                }

                Text {
                    visible: root.settings.servers.length > 0
                    text: "RECENT"
                    color: root.theme.textDim
                    font { family: root.theme.font; pixelSize: 11; weight: Font.DemiBold }
                }
                Repeater {
                    model: root.settings.servers
                    Rectangle {
                        required property string modelData
                        width: col.width; height: 36; radius: 10
                        color: sh.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                        Text {
                            id: kind
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            text: modelData.startsWith("sftp") ? "terminal" : modelData.startsWith("dav") ? "cloud" : "folder_shared"
                            color: root.theme.textDim
                            font { family: root.theme.iconFont; pixelSize: 18 }
                        }
                        Text {
                            anchors { left: kind.right; leftMargin: 10; right: del.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            text: modelData
                            elide: Text.ElideMiddle
                            color: root.theme.text
                            font { family: root.theme.font; pixelSize: 13 }
                        }
                        Text {
                            id: del
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            visible: sh.hovered
                            text: "close"
                            color: root.theme.textDim
                            font { family: root.theme.iconFont; pixelSize: 16 }
                            TapHandler {
                                gesturePolicy: TapHandler.ReleaseWithinBounds
                                onTapped: root.settings.servers = root.settings.servers.filter(s => s !== modelData)
                            }
                        }
                        HoverHandler { id: sh; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: root.connect(modelData) }
                    }
                }

                Item {
                    width: parent.width; height: 36
                    Rectangle {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        width: browse.implicitWidth + 28; height: 34; radius: 10
                        color: bh.hovered ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.10)
                        Text { id: browse; anchors.centerIn: parent; text: "Browse Network"; color: root.theme.text; font { family: root.theme.font; pixelSize: 13; weight: Font.Medium } }
                        HoverHandler { id: bh }
                        TapHandler { onTapped: { Quickshell.execDetached(["thunar", "network:///"]); root.close(); } }
                    }
                    Rectangle {
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: 110; height: 34; radius: 10
                        color: root.theme.accent
                        Text { anchors.centerIn: parent; text: "Connect"; color: "#0b0e1c"; font { family: root.theme.font; pixelSize: 13; weight: Font.DemiBold } }
                        TapHandler { onTapped: root.connect(field.text) }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "connect"
        function open(): void { root.show(""); }
        function close(): void { root.close(); }
    }
}
