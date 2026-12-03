import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// macOS-style dock with intelligent hide.
//
// Visible while nothing on the active workspace overlaps it; hides when a
// window would (any tiled window, since tiles span the full height; floating
// windows only if they intersect the dock). Reveals when the pointer touches
// the bottom edge. Pinned apps live in ~/.config/myshell/dock.json.
PanelWindow {
    id: dock

    required property var modelData       // ShellScreen
    required property var niri            // NiriService
    property var theme: Theme {}
    signal launcherRequested()

    property int baseSize: 48                       // Settings: dockSize
    property bool magnify: true                     // Settings: dockMagnify
    property string behavior: "smart"               // Settings: "smart" | "always" | "autohide"
    readonly property real maxScale: magnify ? 1.55 : 1.0
    readonly property int spacing: 6
    readonly property int margin: 8
    readonly property int bodyHeight: baseSize + 16

    screen: modelData
    anchors { bottom: true; left: true; right: true }
    implicitHeight: 160                    // room for magnified icons + labels
    // "Always": reserve space so windows tile above the dock.
    exclusionMode: behavior === "always" ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: behavior === "always" ? bodyHeight + margin : 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "myshell-dock"

    // Only the dock (or the edge strip while hidden) takes input; the rest
    // of this window lets clicks through to what is underneath.
    mask: Region { item: dock.shown ? inputArea : hotZone }
    BackgroundEffect.blurRegion: Region { item: body; radius: 20 }

    // ---- pinned apps (per user) ----------------------------------------
    readonly property string configDir: Quickshell.env("HOME") + "/.config/myshell"
    Process {
        running: true
        command: ["mkdir", "-p", dock.configDir]
        onExited: config.path = dock.configDir + "/dock.json"
    }
    FileView {
        id: config
        watchChanges: true
        // Reload only for outside edits. Our own write also fires fileChanged,
        // and reloading then would overwrite properties changed in between
        // (e.g. latitude reverting while longitude is being set).
        property real lastWrite: 0
        onFileChanged: if (Date.now() - lastWrite > 1500) reload()
        onAdapterUpdated: { lastWrite = Date.now(); writeAdapter(); }
        onLoadFailed: err => { if (err === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: cfg
            property list<string> pinned: ["firefox-esr", "thunar", "foot", "org.gnome.TextEditor", "myshell-apps", "myshell-settings"]
        }
    }
    function setPinned(id, pin) {
        const list = cfg.pinned.filter(p => p !== id);
        if (pin) list.push(id);
        cfg.pinned = list;
    }

    // ---- model: pinned apps, then running unpinned apps -----------------
    function entryFor(appId) { return niri.entryFor(appId); }
    readonly property var apps: {
        DesktopEntries.applications.values;          // re-evaluate when entries load
        const groups = {};
        for (const w of niri.windows) {
            const e = niri.entryForWindow(w);
            const key = e ? e.id : (w.app_id || "unknown");
            if (!groups[key]) groups[key] = { entry: e, windows: [] };
            groups[key].windows.push(w);
        }
        const pinned = [], running = [];
        for (const id of cfg.pinned) {
            const e = DesktopEntries.byId(id) || entryFor(id);
            if (!e) continue;                        // not installed
            pinned.push({ key: e.id, entry: e, windows: groups[e.id] ? groups[e.id].windows : [], pinned: true });
        }
        for (const key in groups)
            if (!pinned.some(p => p.key === key))
                running.push({ key, entry: groups[key].entry, windows: groups[key].windows, pinned: false });
        return { pinned, running };
    }
    // Flat layout list: launcher, pinned…, separator, running…
    readonly property var items: {
        const list = [{ kind: "launcher" }];
        for (const a of apps.pinned) list.push({ kind: "app", app: a });
        if (apps.running.length) list.push({ kind: "sep" });
        for (const a of apps.running) list.push({ kind: "app", app: a });
        list.push({ kind: "sep" }, { kind: "trash" });
        return list;
    }

    function activate(app, item) {
        if (app.windows.length === 0) {
            if (app.entry) { app.entry.execute(); item.bounce(); }
            return;
        }
        // Most recently focused first; clicking again cycles the app's windows.
        const ts = w => w.focus_timestamp ? w.focus_timestamp.secs * 1e9 + w.focus_timestamp.nanos : 0;
        const sorted = app.windows.slice().sort((a, b) => ts(b) - ts(a));
        const i = sorted.findIndex(w => w.is_focused);
        niri.focusWindow((i >= 0 ? sorted[(i + 1) % sorted.length] : sorted[0]).id);
    }

    function quitApp(app) { for (const w of app.windows) niri.closeWindow(w.id); }

    // ---- trash (empty/full icon kept live with inotify) -------------------------
    property bool trashFull: false
    Process {
        id: trashWatch
        running: true
        command: ["sh", "-c",
            "d=\"${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files\"; mkdir -p \"$d\"; " +
            "while :; do if [ -n \"$(ls -A \"$d\")\" ]; then echo full; else echo empty; fi; " +
            "setpriv --pdeathsig TERM inotifywait -qq -e create,delete,moved_to,moved_from \"$d\" || sleep 5; done"]
        stdout: SplitParser {
            onRead: line => dock.trashFull = line.trim() === "full"
        }
        onExited: trashRestart.start()
    }
    Timer { id: trashRestart; interval: 3000; onTriggered: trashWatch.running = true }

    // ---- intelligent hide ------------------------------------------------
    readonly property var activeWorkspace: niri.activeWorkspaceOn(modelData.name)
    readonly property bool covered: {
        if (!activeWorkspace) return false;
        const bx = (modelData.width - body.width) / 2;
        const by = modelData.height - margin - bodyHeight;
        for (const w of niri.windows) {
            if (w.workspace_id !== activeWorkspace.id) continue;
            if (!w.is_floating) return true;
            const p = w.layout.tile_pos_in_workspace_view;
            const s = w.layout.tile_size;
            if (!p) return true;
            // Workspace view starts below the top bar.
            const wx = p[0], wy = p[1] + theme.barHeight;
            if (wx < bx + body.width && wx + s[0] > bx && wy < by + bodyHeight && wy + s[1] > by) return true;
        }
        return false;
    }
    readonly property bool wantShown: behavior === "always" || dockHover.hovered || itemMenu.visible
                                      || (behavior === "smart" && !covered)
    property bool shown: true
    onWantShownChanged: {
        if (wantShown) { hideTimer.stop(); shown = true; }
        else hideTimer.restart();
    }
    Timer { id: hideTimer; interval: 450; onTriggered: dock.shown = false }

    // ---- content -----------------------------------------------------------
    Item {
        id: content
        anchors.fill: parent

        HoverHandler { id: dockHover }

        // Input region while shown: the dock plus headroom for magnification.
        Item {
            id: inputArea
            x: body.x
            width: body.width
            y: body.y - dock.baseSize * (dock.maxScale - 1) - 8
            height: parent.height - y
        }
        // Input region while hidden: a thin strip at the bottom edge.
        Item {
            id: hotZone
            width: Math.max(body.width, 360)
            x: (parent.width - width) / 2
            height: 2
            anchors.bottom: parent.bottom
        }

        // Slide offset: 0 shown, below the window edge when hidden.
        property real slide: dock.shown ? 0 : dock.bodyHeight + dock.margin + 12
        Behavior on slide { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        Rectangle {
            id: body
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - dock.margin - dock.bodyHeight + content.slide
            width: row.width + 20
            height: dock.bodyHeight
            radius: 20
            color: dock.theme.glass
            border.color: dock.theme.glassBorder
            border.width: 1
        }

        // Magnification: scale by distance from the pointer, measured in the
        // un-magnified layout so the effect is stable while sizes change.
        readonly property real pointerX: dockHover.hovered ? dockHover.point.position.x : -1e6
        readonly property var baseCenters: {
            const widths = dock.items.map(it => it.kind === "sep" ? 9 : dock.baseSize);
            const total = widths.reduce((a, b) => a + b, 0) + dock.spacing * (widths.length - 1);
            let x = (content.width - total) / 2;
            return widths.map(w => { const c = x + w / 2; x += w + dock.spacing; return c; });
        }
        function sizeAt(i) {
            const d = pointerX - baseCenters[i];
            return dock.baseSize * (1 + (dock.maxScale - 1) * Math.exp(-(d * d) / (2 * 64 * 64)));
        }

        Row {
            id: row
            anchors.horizontalCenter: body.horizontalCenter
            anchors.bottom: body.bottom
            anchors.bottomMargin: 8
            spacing: dock.spacing

            Repeater {
                model: dock.items

                Item {
                    id: slot
                    required property var modelData
                    required property int index
                    readonly property real s: modelData.kind === "sep" ? 0 : content.sizeAt(index)
                    width: modelData.kind === "sep" ? 9 : s
                    height: dock.baseSize
                    anchors.bottom: parent ? parent.bottom : undefined

                    Rectangle {
                        visible: slot.modelData.kind === "sep"
                        anchors.centerIn: parent
                        width: 1; height: dock.baseSize * 0.75
                        color: Qt.rgba(1, 1, 1, 0.22)
                    }

                    DockItem {
                        id: icon
                        visible: slot.modelData.kind !== "sep"
                        theme: dock.theme
                        anchors.bottom: parent.bottom
                        size: slot.s
                        app: slot.modelData.kind === "app" ? slot.modelData.app : null
                        glyph: slot.modelData.kind === "launcher" ? "apps" : ""
                        iconName: slot.modelData.kind === "trash" ? (dock.trashFull ? "user-trash-full" : "user-trash") : ""
                        // Papirus' full and empty bins look alike at dock size: badge it.
                        badge: slot.modelData.kind === "trash" && dock.trashFull
                        title: slot.modelData.kind === "trash" ? "Trash"
                             : slot.modelData.kind === "launcher" ? "Applications"
                             : (app && app.entry ? app.entry.name : (app ? app.key : ""))
                        onActivated: {
                            if (slot.modelData.kind === "trash") Quickshell.execDetached(["xdg-open", "trash:///"]);
                            else if (slot.modelData.kind === "launcher") dock.launcherRequested();
                            else dock.activate(app, icon);
                        }
                        onMenuRequested: {
                            if (slot.modelData.kind === "trash") {
                                itemMenu.items = [
                                    { text: "Open", action: () => Quickshell.execDetached(["xdg-open", "trash:///"]) },
                                    { separator: true },
                                    { text: "Empty Trash", enabled: dock.trashFull,
                                      action: () => Quickshell.execDetached(["gio", "trash", "--empty"]) },
                                ];
                                itemMenu.open(icon, "above");
                                return;
                            }
                            if (slot.modelData.kind !== "app") return;
                            const a = app;
                            const items = [];
                            if (a.entry) items.push({ text: "New Window", action: () => { a.entry.execute(); icon.bounce(); } });
                            items.push({ text: a.pinned ? "Remove from Dock" : "Keep in Dock", action: () => dock.setPinned(a.key, !a.pinned) });
                            if (a.windows.length) {
                                items.push({ separator: true });
                                items.push({ text: a.windows.length > 1 ? "Quit (" + a.windows.length + " windows)" : "Quit", action: () => dock.quitApp(a) });
                            }
                            itemMenu.items = items;
                            itemMenu.open(icon, "above");
                        }
                    }
                }
            }
        }
    }

    Menu {
        id: itemMenu
        theme: dock.theme
        anchor.window: dock
        menuWidth: 190
    }
}
