import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Clipboard history picker (Super+Shift+V). History is recorded by
// `wl-paste --watch cliphist store` (started by niri). Type to filter,
// arrows to move, Enter to copy, Delete to remove, Esc to close.
PanelWindow {
    id: cb

    property var theme
    property bool open: false
    property var entries: []          // [{ id, text, image: { size, type, dims } | null }]

    function toggle() { open ? close() : show(); }
    function show() {
        search.text = "";
        list.currentIndex = 0;
        lister.running = true;
        open = true;
        visible = true;
        search.forceActiveFocus();
    }
    function close() { open = false; }

    function pick(entry) {
        if (!entry) return;
        // cliphist decode <id> | wl-copy (the type is detected from the data).
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist decode | wl-copy", "sh", entry.raw]);
        close();
    }
    function remove(entry) {
        if (!entry) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | cliphist delete", "sh", entry.raw]);
        entries = entries.filter(e => e !== entry);
    }
    function wipe() {
        Quickshell.execDetached(["cliphist", "wipe"]);
        entries = [];
    }

    Process {
        id: lister
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                cb.entries = text.split("\n").filter(l => l).map(l => {
                    const tab = l.indexOf("\t");
                    const body = l.slice(tab + 1);
                    // e.g. "[[ binary data 12 KiB png 1280x800 ]]"
                    const m = body.match(/^\[\[ binary data (.+?) (\w+) (\d+x\d+) \]\]$/);
                    return { raw: l, id: l.slice(0, tab), text: body,
                             image: m ? { size: m[1], type: m[2].toUpperCase(), dims: m[3].replace("x", " × ") } : null };
                });
            }
        }
    }

    readonly property var results: {
        const q = search.text.trim().toLowerCase();
        return q ? entries.filter(e => e.text.toLowerCase().includes(q)) : entries;
    }

    screen: Quickshell.screens[0]
    visible: false
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "myshell-clipboard"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    BackgroundEffect.blurRegion: Region { item: card; radius: 22 }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: cb.open ? 0.28 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        onOpacityChanged: if (opacity === 0 && !cb.open) cb.visible = false
        TapHandler { onTapped: cb.close() }
    }

    Rectangle {
        id: card
        width: Math.min(620, parent.width - 80)
        height: Math.min(520, parent.height - 160)
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.16 + (cb.open ? 0 : 14)
        Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        opacity: cb.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        radius: 22
        color: cb.theme.glassStrong
        border.color: cb.theme.glassBorder
        border.width: 1
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

        Rectangle {
            id: field
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            height: 44
            radius: 12
            color: Qt.rgba(1, 1, 1, 0.08)
            Text {
                id: icon
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                text: "content_paste"
                color: cb.theme.textDim
                font { family: cb.theme.iconFont; pixelSize: 20 }
            }
            Text {
                anchors { left: search.left; verticalCenter: parent.verticalCenter }
                visible: search.text === ""
                text: "Search clipboard history"
                color: cb.theme.textDim
                font: search.font
            }
            TextInput {
                id: search
                anchors { left: icon.right; leftMargin: 10; right: clearAll.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                color: cb.theme.text
                font { family: cb.theme.font; pixelSize: 16 }
                onTextChanged: list.currentIndex = 0
                Keys.onEscapePressed: cb.close()
                Keys.onReturnPressed: cb.pick(cb.results[list.currentIndex])
                Keys.onEnterPressed: cb.pick(cb.results[list.currentIndex])
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onDeletePressed: cb.remove(cb.results[list.currentIndex])
            }
            Text {
                id: clearAll
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                visible: cb.entries.length > 0
                text: "Clear"
                color: clearHover.hovered ? cb.theme.text : cb.theme.textDim
                font { family: cb.theme.font; pixelSize: 12; weight: Font.Medium }
                HoverHandler { id: clearHover }
                TapHandler { onTapped: cb.wipe() }
            }
        }

        ListView {
            id: list
            anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; margins: 14; topMargin: 10 }
            clip: true
            spacing: 4
            model: cb.results
            highlightMoveDuration: 0
            delegate: Rectangle {
                required property var modelData
                required property int index
                width: ListView.view.width
                height: modelData.image ? 52 : Math.min(76, Math.max(40, label.implicitHeight + 20))
                radius: 10
                color: index === list.currentIndex ? Qt.rgba(1, 1, 1, 0.14)
                     : rowHover.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                Text {
                    id: kind
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    text: modelData.image ? "image" : "notes"
                    color: cb.theme.textDim
                    font { family: cb.theme.iconFont; pixelSize: 18 }
                }
                Text {
                    id: label
                    anchors { left: kind.right; leftMargin: 10; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    text: modelData.image ? "Image  ·  " + modelData.image.dims + "  ·  " + modelData.image.type + "  ·  " + modelData.image.size
                                          : modelData.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    color: cb.theme.text
                    font { family: modelData.image ? cb.theme.font : "JetBrains Mono"; pixelSize: 13 }
                }
                HoverHandler { id: rowHover }
                TapHandler { onTapped: cb.pick(modelData) }
            }
        }

        Text {
            anchors.centerIn: list
            visible: cb.results.length === 0
            text: cb.entries.length === 0 ? "Nothing copied yet" : "No matches"
            color: cb.theme.textDim
            font { family: cb.theme.font; pixelSize: 14 }
        }
    }

    IpcHandler {
        target: "clipboard"
        function toggle(): void { cb.toggle(); }
    }
}
