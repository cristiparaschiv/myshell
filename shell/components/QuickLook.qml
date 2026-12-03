import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// Quick Look: preview a file without opening an app (Space in Files).
//   images, text/code, PDFs (first page), videos (a frame), folders, and
//   details for everything else. Space/Esc closes, Enter opens.
Scope {
    id: root
    property var theme
    property bool open: false

    property string path: ""
    property string mime: ""
    property real size: 0
    property date modified: new Date()
    property string kindText: ""
    property string textContent: ""
    property string previewImage: ""        // image file to show (the file itself, or a rendered preview)
    property int folderCount: -1
    property string error: ""

    readonly property string name: path.split("/").pop()
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    function show(p) {
        if (!p) return;
        path = p.replace(/^file:\/\//, "");
        mime = ""; textContent = ""; previewImage = ""; folderCount = -1; error = "";
        open = true;
        info.running = true;
    }
    function close() { open = false; }
    function openFile() { Quickshell.execDetached(["xdg-open", path]); close(); }

    function humanSize(b) {
        const u = ["bytes", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (b >= 1000 && i < u.length - 1) { b /= 1000; i++; }
        return (i ? b.toFixed(b < 10 ? 1 : 0) : b) + " " + u[i];
    }

    // 1. What is it?  mime | size | mtime | type
    Process {
        id: info
        command: ["sh", "-c", "file --mime-type -b -- \"$1\"; stat -c '%s|%Y|%F' -- \"$1\"", "sh", root.path]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                root.mime = lines[0] || "";
                const st = (lines[1] || "0|0|").split("|");
                root.size = Number(st[0]);
                root.modified = new Date(Number(st[1]) * 1000);
                root.prepare();
            }
        }
        onExited: code => { if (code !== 0) root.error = "Can't read this file."; }
    }

    // 2. Build a preview for it.
    function prepare() {
        const m = mime;
        if (m === "inode/directory") {
            kindText = "Folder";
            helper.command = ["sh", "-c", "ls -A -- \"$1\" | wc -l", "sh", path];
            helper.mode = "count"; helper.running = true;
        } else if (m.startsWith("image/")) {
            kindText = m.split("/")[1].toUpperCase() + " image";
            previewImage = "file://" + path;
        } else if (m === "application/pdf") {
            kindText = "PDF document";
            const out = runDir + "/myshell-ql";
            helper.command = ["pdftoppm", "-png", "-r", "110", "-f", "1", "-l", "1", "-singlefile", path, out];
            helper.mode = "image:" + out + ".png"; helper.running = true;
        } else if (m.startsWith("video/")) {
            kindText = "Video";
            const out = runDir + "/myshell-ql-video.png";
            helper.command = ["ffmpegthumbnailer", "-i", path, "-o", out, "-s", "1280", "-t", "15%"];
            helper.mode = "image:" + out; helper.running = true;
        } else if (m.startsWith("text/") || /json|xml|javascript|x-sh|yaml|toml|x-python|sql/.test(m) || size === 0) {
            kindText = m.startsWith("text/") ? (m.split("/")[1].replace(/^x-/, "") + " text") : m.split("/")[1];
            helper.command = ["head", "-c", "60000", "--", path];
            helper.mode = "text"; helper.running = true;
        } else {
            kindText = m.split("/")[1] || "File";
        }
    }
    Process {
        id: helper
        property string mode: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (helper.mode === "text") root.textContent = text;
                else if (helper.mode === "count") root.folderCount = parseInt(text.trim());
            }
        }
        onExited: code => {
            if (helper.mode.startsWith("image:")) {
                if (code === 0) root.previewImage = "file://" + helper.mode.slice(6) + "?" + Date.now();
                else root.error = "No preview available.";
            }
        }
    }

    // ---- window ----------------------------------------------------------------------
    PanelWindow {
        screen: Quickshell.screens[0]
        visible: root.open
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "myshell-quicklook"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        BackgroundEffect.blurRegion: Region { item: card; radius: 22 }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: 0.45
            TapHandler { onTapped: root.close() }
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(1100, parent.width - 120)
            height: Math.min(780, parent.height - 120)
            radius: 22
            color: root.theme.glassSolid
            border.color: root.theme.glassBorder
            border.width: 1
            focus: root.open
            Keys.onEscapePressed: root.close()
            Keys.onSpacePressed: root.close()
            Keys.onReturnPressed: root.openFile()
            Keys.onEnterPressed: root.openFile()
            onVisibleChanged: if (visible) forceActiveFocus()
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

            // Header: name, details, Open.
            Item {
                id: header
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                height: 44
                IconImage {
                    id: mimeIcon
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    implicitSize: 36
                    source: Quickshell.iconPath(root.mime === "inode/directory" ? "folder" : root.mime.replace("/", "-"), "text-x-generic")
                }
                Column {
                    anchors { left: mimeIcon.right; leftMargin: 12; right: openBtn.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    Text {
                        width: parent.width
                        text: root.name
                        elide: Text.ElideMiddle
                        color: root.theme.text
                        font { family: root.theme.font; pixelSize: 15; weight: Font.DemiBold }
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: [root.kindText,
                               root.mime === "inode/directory" ? (root.folderCount >= 0 ? root.folderCount + " items" : "") : root.humanSize(root.size),
                               "Modified " + Qt.formatDateTime(root.modified, "d MMM yyyy, HH:mm")].filter(x => x).join("  ·  ")
                        color: root.theme.textDim
                        font { family: root.theme.font; pixelSize: 12 }
                    }
                }
                Rectangle {
                    id: openBtn
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: ol.implicitWidth + 28; height: 32; radius: 16
                    color: root.theme.accent
                    Text { id: ol; anchors.centerIn: parent; text: "Open"; color: "#0b0e1c"; font { family: root.theme.font; pixelSize: 13; weight: Font.DemiBold } }
                    TapHandler { onTapped: root.openFile() }
                }
            }

            // Preview area.
            Rectangle {
                id: area
                anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 18; topMargin: 12 }
                radius: 14
                color: Qt.rgba(0, 0, 0, 0.25)
                clip: true

                Image {
                    anchors { fill: parent; margins: 12 }
                    visible: root.previewImage !== ""
                    source: root.previewImage
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    sourceSize: Qt.size(area.width * 2, area.height * 2)
                    cache: false
                    smooth: true
                    mipmap: true
                }
                Rectangle {                                     // play badge on video frames
                    visible: root.mime.startsWith("video/") && root.previewImage !== ""
                    anchors.centerIn: parent
                    width: 72; height: 72; radius: 36
                    color: Qt.rgba(0, 0, 0, 0.55)
                    Text { anchors.centerIn: parent; text: "play_arrow"; color: "white"; font { family: root.theme.iconFont; pixelSize: 44 } }
                    TapHandler { onTapped: root.openFile() }
                }

                Flickable {
                    anchors { fill: parent; margins: 16 }
                    visible: root.textContent !== "" && root.previewImage === ""
                    contentHeight: textView.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Text {
                        id: textView
                        width: parent.width
                        text: root.textContent
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        color: "#dde2f5"
                        font { family: "JetBrains Mono"; pixelSize: 13 }
                    }
                }

                // Folder / anything else: big icon.
                Column {
                    anchors.centerIn: parent
                    visible: root.previewImage === "" && root.textContent === ""
                    spacing: 12
                    IconImage {
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitSize: 128
                        source: mimeIcon.source
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.error || (root.mime === "inode/directory" ? (root.folderCount >= 0 ? root.folderCount + " items" : "")
                                                                             : "No preview for this kind of file")
                        color: root.theme.textDim
                        font { family: root.theme.font; pixelSize: 13 }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "quicklook"
        function preview(path: string): void { root.show(path); }   // ("show" clashes with the ipc CLI)
        function close(): void { root.close(); }
    }
}
