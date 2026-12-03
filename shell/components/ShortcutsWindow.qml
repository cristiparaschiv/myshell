import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Keyboard Shortcuts overlay (Super+Shift+/). Built from niri's live config
// (/etc/niri/config.kdl + the Settings include), so it always matches what the
// keys actually do; plus a few non-niri keys (Alt-Tab, inside the launcher).
Scope {
    id: root
    property var theme
    property bool open: false

    function toggle() { open ? close() : show(); }
    function show() {
        systemFile.reload();
        userFile.reload();
        search.text = "";
        open = true;
        search.forceActiveFocus();
    }
    function close() { open = false; }

    FileView { id: systemFile; path: "/etc/niri/config.kdl"; printErrors: false }
    FileView { id: userFile; path: Quickshell.env("HOME") + "/.config/myshell/niri.kdl"; printErrors: false }

    // ---- parsing -----------------------------------------------------------------
    // Lines inside top-level `binds { … }` blocks:
    //   Mod+T hotkey-overlay-title="Open a Terminal" { spawn "foot"; }
    function bindsIn(text) {
        const out = [];
        let inBinds = false;
        for (const raw of (text || "").split("\n")) {
            const line = raw.replace(/\/\/.*$/, "");
            if (/^binds\s*\{/.test(line)) { inBinds = true; continue; }
            if (inBinds && /^\}/.test(line)) { inBinds = false; continue; }
            if (!inBinds) continue;
            const m = line.match(/^\s*([A-Za-z0-9_+]+)\s*(.*?)\{\s*(.*?)\s*;?\s*\}\s*$/);
            if (!m) continue;
            const t = m[2].match(/hotkey-overlay-title=(null|"([^"]*)")/);
            out.push({ keys: m[1], title: t ? (t[1] === "null" ? null : t[2]) : undefined, action: m[3] });
        }
        return out;
    }

    readonly property var ipcNames: ({
        "launcher toggle": "Applications", "launcher search \":\"": "Emoji picker",
        "clipboard toggle": "Clipboard history", "lock lock": "Lock the screen",
        "osd volumeUp": "Volume up", "osd volumeDown": "Volume down", "osd volumeMute": "Mute",
        "osd micMute": "Mute microphone", "osd brightnessUp": "Brightness up", "osd brightnessDown": "Brightness down",
        "osd playPause": "Play / pause", "osd stop": "Stop playback", "osd next": "Next track", "osd previous": "Previous track",
        "shortcuts toggle": "Keyboard shortcuts", "tools record": "Record the screen",
        "tools pickColor": "Pick a colour", "tools copyText": "Copy text from screen",
    })
    readonly property var actionNames: ({
        "close-window": "Close window", "maximize-column": "Maximise column", "fullscreen-window": "Full screen",
        "toggle-windowed-fullscreen": "Full screen inside the column", "toggle-window-floating": "Float / tile window",
        "switch-focus-between-floating-and-tiling": "Switch between floating and tiled",
        "center-column": "Centre column", "center-visible-columns": "Centre visible columns",
        "expand-column-to-available-width": "Expand column to fill", "toggle-column-tabbed-display": "Show column as tabs",
        "switch-preset-column-width": "Cycle column width", "switch-preset-column-width-back": "Cycle column width back",
        "switch-preset-window-height": "Cycle window height", "reset-window-height": "Reset window height",
        "consume-window-into-column": "Pull window into column", "expel-window-from-column": "Push window out of column",
        "consume-or-expel-window-left": "Move window into/out of the column on the left",
        "consume-or-expel-window-right": "Move window into/out of the column on the right",
        "toggle-overview": "Overview", "show-hotkey-overlay": "Keyboard shortcuts", "screenshot": "Screenshot (select area)",
        "screenshot-screen": "Screenshot of the screen", "screenshot-window": "Screenshot of a window",
        "quit": "Log out", "power-off-monitors": "Turn off displays",
        "toggle-keyboard-shortcuts-inhibit": "Let the app capture all keys",
        "focus-column-first": "Focus first column", "focus-column-last": "Focus last column",
        "move-column-to-first": "Move column to the start", "move-column-to-last": "Move column to the end",
        "focus-workspace-previous": "Previous workspace", "switch-layout": "Next keyboard layout",
    })
    function humanize(a) {
        a = a.replace(/-/g, " ");
        return a.charAt(0).toUpperCase() + a.slice(1);
    }
    function describe(b) {
        if (b.title) return b.title.replace(/: [a-z0-9]+$/, "");            // "Open a Terminal: foot" -> "Open a Terminal"
        const a = b.action.trim();
        const ipc = a.match(/"call" "(\w+)" "(\w+)"(?: "(.*)")?/);
        if (ipc) return ipcNames[ipc[1] + " " + ipc[2] + (ipc[3] !== undefined ? " \"" + ipc[3] + "\"" : "")] || humanize(ipc[2]);
        if (/^spawn-sh /.test(a) && a.includes("orca")) return "Screen reader";
        const spawn = a.match(/^spawn(?:-sh)? "([^"]+)"/);
        if (spawn) return "Run " + spawn[1].split(" ")[0];
        const name = a.split(/[\s;]/)[0];
        if (actionNames[name]) return actionNames[name];
        const arg = a.match(/^[\w-]+\s+(\S+)/);
        // "focus-workspace 3" -> "Focus workspace 3"
        return humanize(name) + (arg ? " " + arg[1].replace(/"/g, "") : "");
    }
    function category(b) {
        const a = b.action, k = b.keys;
        if (k.startsWith("XF86")) return "Media & hardware keys";
        if (a.startsWith("screenshot")) return "Screenshots";
        if (/workspace/.test(a)) return "Workspaces";
        if (/^(focus|move)-(column|window|monitor)|^focus-|^move-/.test(a) && !/to-workspace/.test(a)) return "Focus & move";
        if (/^(spawn|toggle-overview|show-hotkey-overlay)/.test(a)) return "Apps & shell";
        if (/^(quit|power-off|toggle-keyboard-shortcuts-inhibit)/.test(a)) return "System";
        return "Windows";
    }
    readonly property var order: ["Apps & shell", "Windows", "Focus & move", "Workspaces", "Screenshots",
                                  "Switching windows", "Gestures", "In the launcher", "Media & hardware keys", "System"]

    // Keys that aren't niri binds.
    readonly property var extras: [
        { cat: "Switching windows", text: "Next / previous window (recent first)", keys: ["Alt+Tab", "Alt+Shift+Tab"] },
        { cat: "Switching windows", text: "Next window of the same app", keys: ["Alt+Grave"] },
        { cat: "Gestures", text: "Switch workspace", keys: ["3 fingers ↑↓", "Super+Middle-drag ↑↓"] },
        { cat: "Gestures", text: "Move between windows", keys: ["3 fingers ←→", "Super+Middle-drag ←→"] },
        { cat: "Gestures", text: "Open / close the overview", keys: ["4 fingers ↑↓"] },
        { cat: "In the launcher", text: "Move through results", keys: ["Up", "Down"] },
        { cat: "In the launcher", text: "Open / copy the selected result", keys: ["Return"] },
        { cat: "In the launcher", text: "Emoji: start the search with a colon", keys: ["Colon"] },
        { cat: "In the launcher", text: "Close", keys: ["Escape"] },
    ]

    readonly property var sections: {
        const binds = bindsIn(systemFile.text()).concat(bindsIn(userFile.text()));
        const rows = {};                                       // cat -> text -> keys[]
        const add = (cat, text, keys) => {
            rows[cat] = rows[cat] || {};
            rows[cat][text] = (rows[cat][text] || []).concat(keys.filter(k => !(rows[cat][text] || []).includes(k)));
        };
        for (const b of binds) {
            if (b.title === null && !b.action.includes("orca")) continue;   // explicitly hidden
            add(category(b), describe(b), [b.keys]);
        }
        for (const e of extras) add(e.cat, e.text, e.keys);
        const q = search.text.trim().toLowerCase();
        return order.filter(c => rows[c]).map(c => ({
            title: c,
            rows: Object.keys(rows[c]).map(t => ({ text: t, keys: rows[c][t] }))
                .filter(r => !q || r.text.toLowerCase().includes(q) || r.keys.some(k => prettyKeys(k).join(" ").toLowerCase().includes(q)))
        })).filter(s => s.rows.length);
    }

    readonly property var keyNames: ({
        Mod: "Super", Super: "Super", Ctrl: "Ctrl", Shift: "Shift", Alt: "Alt",
        Left: "←", Right: "→", Up: "↑", Down: "↓", Page_Up: "Page Up", Page_Down: "Page Down",
        WheelScrollDown: "Scroll ↓", WheelScrollUp: "Scroll ↑", WheelScrollLeft: "Scroll ←", WheelScrollRight: "Scroll →",
        BracketLeft: "[", BracketRight: "]", Comma: ",", Period: ".", Slash: "/", Minus: "−", Equal: "=",
        Space: "Space", Return: "Enter", Escape: "Esc", Tab: "Tab", Grave: "`", Colon: ":", Print: "Print Screen",
        XF86AudioRaiseVolume: "Volume Up", XF86AudioLowerVolume: "Volume Down", XF86AudioMute: "Mute",
        XF86AudioMicMute: "Mic Mute", XF86MonBrightnessUp: "Brightness Up", XF86MonBrightnessDown: "Brightness Down",
        XF86AudioPlay: "Play", XF86AudioStop: "Stop", XF86AudioNext: "Next", XF86AudioPrev: "Previous",
    })
    function prettyKeys(combo) {
        return combo.split("+").map(k => keyNames[k] || (k.length === 1 ? k.toUpperCase() : k.replace(/_/g, " ")));
    }

    // ---- window ---------------------------------------------------------------------
    PanelWindow {
        screen: Quickshell.screens[0]
        visible: root.open
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "myshell-shortcuts"
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        BackgroundEffect.blurRegion: Region { item: card; radius: 24 }

        Rectangle {
            anchors.fill: parent
            color: "black"
            opacity: 0.32
            TapHandler { onTapped: root.close() }
        }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(980, parent.width - 80)
            height: Math.min(720, parent.height - 100)
            radius: 24
            color: root.theme.glassSolid
            border.color: root.theme.glassBorder
            border.width: 1
            TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

            Item {
                id: header
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 22 }
                height: 40
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Keyboard Shortcuts"
                    color: root.theme.text
                    font { family: root.theme.font; pixelSize: 22; weight: Font.Bold }
                }
                Rectangle {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    width: 280; height: 36; radius: 10
                    color: Qt.rgba(1, 1, 1, 0.08)
                    Text {
                        id: sIcon
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        text: "search"; color: root.theme.textDim
                        font { family: root.theme.iconFont; pixelSize: 18 }
                    }
                    Text {
                        anchors { left: search.left; verticalCenter: parent.verticalCenter }
                        visible: search.text === ""
                        text: "Search shortcuts"
                        color: root.theme.textDim
                        font: search.font
                    }
                    TextInput {
                        id: search
                        anchors { left: sIcon.right; leftMargin: 8; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        color: root.theme.text
                        font { family: root.theme.font; pixelSize: 13 }
                        Keys.onEscapePressed: root.close()
                        Keys.onDownPressed: flick.contentY = Math.min(flick.contentHeight - flick.height, flick.contentY + 60)
                        Keys.onUpPressed: flick.contentY = Math.max(0, flick.contentY - 60)
                    }
                }
            }

            Flickable {
                id: flick
                anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: parent.bottom; margins: 22; topMargin: 14 }
                contentHeight: body.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: body
                    width: flick.width
                    spacing: 18

                    Repeater {
                        model: root.sections
                        Column {
                            required property var modelData
                            width: body.width
                            spacing: 6
                            Text {
                                text: modelData.title.toUpperCase()
                                color: root.theme.accent
                                font { family: root.theme.font; pixelSize: 11; weight: Font.Bold; letterSpacing: 0.6 }
                            }
                            Grid {
                                columns: 2
                                columnSpacing: 24
                                rowSpacing: 2
                                Repeater {
                                    model: modelData.rows
                                    Item {
                                        id: row
                                        required property var modelData
                                        width: (body.width - 24) / 2
                                        height: 30
                                        Text {
                                            anchors { left: parent.left; right: keys.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                            text: row.modelData.text
                                            elide: Text.ElideRight
                                            color: root.theme.text
                                            font { family: root.theme.font; pixelSize: 13 }
                                        }
                                        Row {
                                            id: keys
                                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                                            spacing: 6
                                            Repeater {
                                                // Up to two alternatives, "or" between them.
                                                model: row.modelData.keys.slice(0, 2)
                                                Row {
                                                    required property string modelData
                                                    required property int index
                                                    spacing: 3
                                                    Text {
                                                        visible: index > 0
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        text: "or"
                                                        color: root.theme.textDim
                                                        font { family: root.theme.font; pixelSize: 10 }
                                                        rightPadding: 3
                                                    }
                                                    Repeater {
                                                        model: root.prettyKeys(modelData)
                                                        Rectangle {
                                                            required property string modelData
                                                            anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                                                            width: Math.max(22, kl.implicitWidth + 12)
                                                            height: 22
                                                            radius: 5
                                                            color: Qt.rgba(1, 1, 1, 0.10)
                                                            border.color: Qt.rgba(1, 1, 1, 0.14)
                                                            Rectangle {               // keycap bottom edge
                                                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 1 }
                                                                height: 2; radius: 1
                                                                color: Qt.rgba(0, 0, 0, 0.25)
                                                            }
                                                            Text {
                                                                id: kl
                                                                anchors.centerIn: parent
                                                                text: modelData
                                                                color: root.theme.text
                                                                font { family: root.theme.font; pixelSize: 11; weight: Font.Medium }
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
                    }
                    Text {
                        visible: root.sections.length === 0
                        text: "No shortcuts match “" + search.text + "”."
                        color: root.theme.textDim
                        font { family: root.theme.font; pixelSize: 13 }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "shortcuts"
        function toggle(): void { root.toggle(); }
    }
}
