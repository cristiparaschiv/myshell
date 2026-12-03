import QtQuick
import Quickshell
import Quickshell.Io

// Live niri state from `niri msg --json event-stream`, plus actions.
// `windows` and `workspaces` are plain arrays of niri's IPC objects
// (snake_case fields, see niri-ipc); they are reassigned on every change so
// QML bindings update.
Item {
    id: root

    property var windows: []
    property var workspaces: []
    property var keyboardLayouts: []        // niri's layout names
    property int keyboardLayoutIndex: 0
    readonly property string keyboardLayoutName: keyboardLayouts[keyboardLayoutIndex] || ""
    signal keyboardLayoutSwitched(string name)
    readonly property var focusedWindow: windows.find(w => w.is_focused) || null

    function workspacesOn(output) {
        return workspaces.filter(ws => ws.output === output).sort((a, b) => a.idx - b.idx);
    }
    function activeWorkspaceOn(output) {
        return workspaces.find(ws => ws.output === output && ws.is_active) || null;
    }
    function windowsOnWorkspace(id) {
        return windows.filter(w => w.workspace_id === id);
    }

    // ---- app_id -> desktop entry ------------------------------------------
    // Wayland app_ids don't always equal desktop file ids (e.g. "mousepad"
    // vs "org.xfce.mousepad"). Try exact, Quickshell's heuristic, then
    // reverse-DNS suffix / StartupWMClass / name matches. Hits are cached.
    // The shell's own windows share Quickshell's app_id; map by title.
    readonly property var ownWindows: ({ "System Settings": "myshell-settings", "Apps": "myshell-apps", "Welcome": "myshell-welcome" })
    function entryForWindow(w) {
        if (!w) return null;
        const own = ownWindows[w.title];
        return own ? DesktopEntries.byId(own) : entryFor(w.app_id);
    }

    property var _entryCache: ({})
    function entryFor(appId) {
        if (!appId) return null;
        if (_entryCache[appId]) return _entryCache[appId];
        const apps = DesktopEntries.applications.values;
        const id = appId.toLowerCase();
        const e = DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId)
               || apps.find(a => a.id.toLowerCase().endsWith("." + id))
               || apps.find(a => (a.startupClass || "").toLowerCase() === id)
               || apps.find(a => a.name.toLowerCase() === id)
               || null;
        if (e) _entryCache[appId] = e;
        return e;
    }

    // ---- actions --------------------------------------------------------
    function action(args) { Quickshell.execDetached(["niri", "msg", "action"].concat(args)); }
    function focusWindow(id) { action(["focus-window", "--id", String(id)]); }
    function closeWindow(id) { action(["close-window", "--id", String(id)]); }
    function toggleFloating(id) { action(["toggle-window-floating", "--id", String(id)]); }
    function focusWorkspace(idx) { action(["focus-workspace", String(idx)]); }
    function quit() { action(["quit", "--skip-confirmation"]); }
    function nextKeyboardLayout() { action(["switch-layout", "next"]); }
    function setKeyboardLayout(index) { action(["switch-layout", String(index)]); }

    // ---- event stream -----------------------------------------------------
    function upsertWindow(win) {
        const list = windows.filter(w => w.id !== win.id);
        if (win.is_focused) for (const w of list) w.is_focused = false;
        list.push(win);
        windows = list;
    }

    function handle(ev) {
        if (ev.WorkspacesChanged) {
            workspaces = ev.WorkspacesChanged.workspaces;
        } else if (ev.WorkspaceActivated) {
            const { id, focused } = ev.WorkspaceActivated;
            const target = workspaces.find(ws => ws.id === id);
            if (!target) return;
            workspaces = workspaces.map(ws => Object.assign({}, ws, {
                is_active: ws.output === target.output ? ws.id === id : ws.is_active,
                is_focused: focused ? ws.id === id : ws.is_focused,
            }));
        } else if (ev.WorkspaceActiveWindowChanged) {
            const { workspace_id, active_window_id } = ev.WorkspaceActiveWindowChanged;
            workspaces = workspaces.map(ws => ws.id === workspace_id
                ? Object.assign({}, ws, { active_window_id }) : ws);
        } else if (ev.WorkspaceUrgencyChanged) {
            const { id, urgent } = ev.WorkspaceUrgencyChanged;
            workspaces = workspaces.map(ws => ws.id === id ? Object.assign({}, ws, { is_urgent: urgent }) : ws);
        } else if (ev.WindowsChanged) {
            windows = ev.WindowsChanged.windows;
        } else if (ev.WindowOpenedOrChanged) {
            upsertWindow(ev.WindowOpenedOrChanged.window);
        } else if (ev.WindowClosed) {
            windows = windows.filter(w => w.id !== ev.WindowClosed.id);
        } else if (ev.WindowFocusChanged) {
            const id = ev.WindowFocusChanged.id;
            windows = windows.map(w => Object.assign({}, w, { is_focused: w.id === id }));
        } else if (ev.WindowUrgencyChanged) {
            const { id, urgent } = ev.WindowUrgencyChanged;
            windows = windows.map(w => w.id === id ? Object.assign({}, w, { is_urgent: urgent }) : w);
        } else if (ev.WindowFocusTimestampChanged) {
            const { id, focus_timestamp } = ev.WindowFocusTimestampChanged;
            windows = windows.map(w => w.id === id ? Object.assign({}, w, { focus_timestamp }) : w);
        } else if (ev.KeyboardLayoutsChanged) {
            keyboardLayouts = ev.KeyboardLayoutsChanged.keyboard_layouts.names;
            keyboardLayoutIndex = ev.KeyboardLayoutsChanged.keyboard_layouts.current_idx;
        } else if (ev.KeyboardLayoutSwitched) {
            keyboardLayoutIndex = ev.KeyboardLayoutSwitched.idx;
            keyboardLayoutSwitched(keyboardLayouts[keyboardLayoutIndex] || "");
        } else if (ev.WindowLayoutsChanged) {
            const changes = new Map(ev.WindowLayoutsChanged.changes);
            windows = windows.map(w => changes.has(w.id) ? Object.assign({}, w, { layout: changes.get(w.id) }) : w);
        }
    }

    Process {
        id: stream
        command: ["niri", "msg", "--json", "event-stream"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try { root.handle(JSON.parse(line)); }
                catch (e) { console.warn("niri event parse error:", e, line); }
            }
        }
        // niri restarted or the pipe broke: reconnect.
        onExited: restart.start()
    }
    Timer { id: restart; interval: 1000; onTriggered: stream.running = true }
}
