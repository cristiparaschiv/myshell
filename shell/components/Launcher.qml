import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

// Spotlight + Launchpad.
//   empty query    grid of all apps
//   typing         calculator/conversions (Enter copies), apps, files in your
//                  home folder, and "Search the web"
//   ":smile"       emoji picker (Enter copies the emoji)
// Arrows move, Enter activates, Esc or a click outside closes.
PanelWindow {
    id: launcher

    property var theme
    property bool open: false
    signal connectRequested(string url)
    // System actions offered in results: [{ name, keywords, icon, state?, run }]
    property var commands: []
    function matchCommands(q) {
        if (q.length < 2) return [];
        // Destructive commands (shut down, log out…) never come first, so Enter can't trigger them by accident.
        return commands.filter(c => (c.name + " " + (c.keywords || "")).toLowerCase().split(/[\s·,]+/)
                                     .some(w => w.startsWith(q)) || c.name.toLowerCase().includes(q))
            .sort((a, b) => (!!a.danger - !!b.danger)).slice(0, 5);
    }

    function toggle() { open ? close() : show(); }
    function show() {
        search.text = "";
        grid.currentIndex = 0;
        list.currentIndex = 0;
        open = true;
        visible = true;
        search.forceActiveFocus();
    }
    function close() { open = false; }
    function showWith(text) { show(); search.text = text; search.cursorPosition = text.length; }
    function launch(entry) {
        if (!entry) return;
        entry.execute();
        close();
    }
    function copy(text, what) {
        Quickshell.execDetached(["wl-copy", "--", text]);
        Quickshell.execDetached(["notify-send", "-a", "Launcher", "-i", "edit-copy", what + " copied", text]);
        close();
    }

    screen: Quickshell.screens[0]
    visible: false
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "myshell-launcher"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    BackgroundEffect.blurRegion: Region { item: card; radius: 24 }

    readonly property string query: search.text.trim()
    readonly property string home: Quickshell.env("HOME")

    // ---- apps -------------------------------------------------------------------
    // Helper entries that duplicate a real app.
    readonly property var hidden: ["footclient", "foot-server"]
    readonly property var allApps: DesktopEntries.applications.values
        .filter(e => !e.noDisplay && !launcher.hidden.includes(e.id))
        .sort((a, b) => a.name.localeCompare(b.name))

    function score(e, q) {
        const name = e.name.toLowerCase();
        if (name === q) return 100;
        if (name.startsWith(q)) return 80;
        if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 60;
        if (name.includes(q)) return 40;
        const extra = [e.genericName || "", (e.keywords || []).join(" "), e.comment || "", e.id || ""].join(" ").toLowerCase();
        if (extra.includes(q)) return 20;
        let i = 0;
        for (const ch of name) if (ch === q[i]) i++;          // subsequence: "ffx" -> "firefox"
        return i === q.length ? 10 : 0;
    }
    function matchApps(q) {
        return allApps.map(e => ({ e, s: score(e, q) })).filter(x => x.s > 0)
            .sort((a, b) => b.s - a.s || a.e.name.localeCompare(b.e.name)).map(x => x.e);
    }

    // ---- calculator (scripts/calc.sh -> qalc) -------------------------------------
    property string calcResult: ""
    Process {
        id: calc
        stdout: StdioCollector { onStreamFinished: launcher.calcResult = text.trim() }
        onExited: code => { if (code !== 0) launcher.calcResult = ""; }
    }
    // ---- files (fd in $HOME) ----------------------------------------------------------
    property var fileResults: []
    Process {
        id: files
        stdout: StdioCollector {
            onStreamFinished: launcher.fileResults = text.split("\n").filter(l => l).slice(0, 6)
        }
    }
    Timer {
        id: debounce
        interval: 140
        onTriggered: {
            const q = launcher.query;
            if (q && !q.startsWith(":")) {
                calc.running = false;
                calc.command = ["sh", Quickshell.shellDir + "/scripts/calc.sh", q];
                calc.running = true;
            } else launcher.calcResult = "";
            if (q.length >= 3 && !q.startsWith(":")) {
                files.running = false;
                files.command = ["fdfind", "--max-results", "6", "--ignore-case", "--max-depth", "6", "--", q, launcher.home];
                files.running = true;
            } else launcher.fileResults = [];
        }
    }

    // ---- emoji (Unicode emoji-test.txt) ----------------------------------------------
    property var emoji: []
    FileView {
        id: emojiFile
        path: ""
        onLoaded: {
            const list = [];
            for (const line of text().split("\n")) {
                // "1F600 ; fully-qualified # 😀 E1.0 grinning face"
                const m = line.match(/; fully-qualified\s+# (\S+) E[\d.]+ (.+)$/);
                if (m) list.push({ char: m[1], name: m[2] });
            }
            launcher.emoji = list;
        }
    }
    function emojiMatches(q) {
        if (!emoji.length) { emojiFile.path = "/usr/share/unicode/emoji/emoji-test.txt"; return []; }
        const words = q.toLowerCase().split(/\s+/).filter(w => w);
        return emoji.filter(e => words.every(w => e.name.includes(w))).slice(0, 40);
    }

    // ---- combined results ----------------------------------------------------------------
    readonly property var results: {
        const q = query.toLowerCase();
        if (!q) return [];
        if (q.startsWith(":")) {
            return emojiMatches(q.slice(1)).map(e => ({ kind: "emoji", title: e.name, glyphText: e.char,
                run: () => launcher.copy(e.char, "Emoji") }));
        }
        const out = [];
        if (/^(smb|sftp|ssh|ftp|dav|davs|nfs):\/\//i.test(query) || query.startsWith("\\\\"))
            out.push({ kind: "connect", title: "Connect to " + query, subtitle: "Open in Files", glyph: "dns",
                       run: () => { launcher.connectRequested(query); launcher.close(); } });
        for (const c of matchCommands(q))
            out.push({ kind: "command", title: c.name + (c.state ? "  ·  " + c.state : ""), subtitle: c.hint || "Command",
                       glyph: c.icon, run: () => { launcher.close(); c.run(); } });
        if (calcResult) out.push({ kind: "calc", title: calcResult, subtitle: "Press Enter to copy", glyph: "calculate",
                                   run: () => launcher.copy(calcResult, "Result") });
        for (const e of matchApps(q).slice(0, 6))
            out.push({ kind: "app", title: e.name, subtitle: e.genericName || e.comment || "Application", icon: e.icon,
                       run: () => launcher.launch(e) });
        for (const f of fileResults) {
            const isDir = f.endsWith("/");
            const path = isDir ? f.slice(0, -1) : f;
            const name = path.split("/").pop();
            const dir = path.slice(0, -name.length - 1).replace(home, "~");
            out.push({ kind: "file", title: name, subtitle: dir, glyph: isDir ? "folder" : "description",
                       run: () => { Quickshell.execDetached(["xdg-open", path]); launcher.close(); } });
        }
        out.push({ kind: "web", title: "Search the web for “" + query + "”", subtitle: "DuckDuckGo", glyph: "travel_explore",
                   run: () => { Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(query)]); launcher.close(); } });
        return out;
    }
    onResultsChanged: list.currentIndex = 0

    function activate() {
        if (!query) launch(allApps[grid.currentIndex]);
        else if (results[list.currentIndex]) results[list.currentIndex].run();
    }

    // ---- visuals -------------------------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: launcher.open ? 0.28 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        onOpacityChanged: if (opacity === 0 && !launcher.open) launcher.visible = false
        TapHandler { onTapped: launcher.close() }
    }

    Rectangle {
        id: card
        width: Math.min(760, parent.width - 80)
        height: Math.min(560, parent.height - 160)
        anchors.horizontalCenter: parent.horizontalCenter
        // Slide (not scale): a scale transform doesn't update the blur region.
        y: parent.height * 0.16 + (launcher.open ? 0 : 14)
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        opacity: launcher.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
        radius: 24
        color: launcher.theme.glassStrong
        border.color: launcher.theme.glassBorder
        border.width: 1
        // Exclusive grab: clicks inside the card must not reach the dim layer.
        TapHandler { gesturePolicy: TapHandler.ReleaseWithinBounds }

        Rectangle {
            id: field
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            height: 48
            radius: 14
            color: Qt.rgba(1, 1, 1, 0.08)

            Text {
                id: glass
                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                text: "search"
                color: launcher.theme.textDim
                font { family: launcher.theme.iconFont; pixelSize: 22 }
            }
            Text {
                anchors { left: search.left; verticalCenter: parent.verticalCenter }
                visible: search.text === ""
                text: "Search apps, files, maths…   :emoji"
                color: launcher.theme.textDim
                font: search.font
            }
            TextInput {
                id: search
                anchors { left: glass.right; leftMargin: 10; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                color: launcher.theme.text
                font { family: launcher.theme.font; pixelSize: 20 }
                selectByMouse: true
                onTextChanged: { grid.currentIndex = 0; debounce.restart(); }
                Keys.onEscapePressed: launcher.close()
                Keys.onReturnPressed: launcher.activate()
                Keys.onEnterPressed: launcher.activate()
                Keys.onDownPressed: launcher.query ? list.incrementCurrentIndex() : grid.moveCurrentIndexDown()
                Keys.onUpPressed: launcher.query ? list.decrementCurrentIndex() : grid.moveCurrentIndexUp()
                Keys.onTabPressed: launcher.query ? list.incrementCurrentIndex() : grid.moveCurrentIndexRight()
                Keys.onPressed: event => {
                    if (launcher.query) return;
                    if (event.key === Qt.Key_Right && cursorPosition === text.length) { grid.moveCurrentIndexRight(); event.accepted = true; }
                    else if (event.key === Qt.Key_Left && cursorPosition === 0) { grid.moveCurrentIndexLeft(); event.accepted = true; }
                }
            }
        }

        // Empty query: all apps.
        GridView {
            id: grid
            visible: !launcher.query
            anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; margins: 16; topMargin: 12 }
            clip: true
            readonly property int columns: Math.max(4, Math.floor(width / 120))
            cellWidth: width / columns
            cellHeight: 112
            model: launcher.allApps
            highlightMoveDuration: 0
            delegate: Item {
                required property var modelData
                required property int index
                width: grid.cellWidth
                height: grid.cellHeight
                Rectangle {
                    anchors { fill: parent; margins: 4 }
                    radius: 14
                    color: index === grid.currentIndex ? Qt.rgba(1, 1, 1, 0.14)
                         : cellHover.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent"
                }
                IconImage {
                    id: appIcon
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 14 }
                    implicitSize: 56
                    source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                    mipmap: true
                }
                Text {
                    anchors { top: appIcon.bottom; topMargin: 8; left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8 }
                    horizontalAlignment: Text.AlignHCenter
                    text: modelData.name
                    elide: Text.ElideRight
                    color: launcher.theme.text
                    font { family: launcher.theme.font; pixelSize: 12; weight: Font.Medium }
                }
                HoverHandler { id: cellHover }
                TapHandler { onTapped: launcher.launch(modelData) }
            }
        }

        // Typing: mixed results.
        ListView {
            id: list
            visible: !!launcher.query
            anchors { left: parent.left; right: parent.right; top: field.bottom; bottom: parent.bottom; margins: 16; topMargin: 10 }
            clip: true
            spacing: 2
            model: launcher.results
            highlightMoveDuration: 0
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                width: ListView.view.width
                height: modelData.kind === "calc" ? 64 : 48
                radius: 12
                color: index === list.currentIndex ? Qt.rgba(1, 1, 1, 0.14)
                     : rowHover.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent"

                Item {
                    id: lead
                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 34; height: 34
                    IconImage {
                        anchors.fill: parent
                        visible: !!row.modelData.icon
                        source: row.modelData.icon ? Quickshell.iconPath(row.modelData.icon, "application-x-executable") : ""
                        mipmap: true
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !!row.modelData.glyph
                        text: row.modelData.glyph || ""
                        color: row.modelData.kind === "calc" ? launcher.theme.accent : launcher.theme.textDim
                        font { family: launcher.theme.iconFont; pixelSize: 24 }
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: !!row.modelData.glyphText
                        text: row.modelData.glyphText || ""
                        font { family: "Noto Color Emoji"; pixelSize: 26 }
                    }
                }
                Column {
                    anchors { left: lead.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    Text {
                        width: parent.width
                        text: row.modelData.title
                        elide: Text.ElideMiddle
                        color: launcher.theme.text
                        font {
                            family: launcher.theme.font
                            pixelSize: row.modelData.kind === "calc" ? 24 : 14
                            weight: row.modelData.kind === "calc" ? Font.DemiBold : Font.Medium
                        }
                    }
                    Text {
                        width: parent.width
                        visible: !!row.modelData.subtitle
                        text: row.modelData.subtitle || ""
                        elide: Text.ElideMiddle
                        color: launcher.theme.textDim
                        font { family: launcher.theme.font; pixelSize: 11 }
                    }
                }
                HoverHandler { id: rowHover }
                TapHandler { onTapped: row.modelData.run() }
            }
        }
    }
}
