import QtQuick
import Quickshell
import Quickshell.Io

// Finds plugins (folders with a manifest.json) in the built-in and the user
// plugin directories, and exposes the enabled ones for the bar and the
// control center. See plugins/README.md for the format and the API.
Item {
    id: root

    required property var settings
    required property var api                    // object handed to every plugin

    readonly property string userDir: Quickshell.env("HOME") + "/.local/share/myshell/plugins"
    readonly property string builtinDir: Quickshell.shellDir + "/plugins"

    property var plugins: []                     // all discovered: [{ id, name, ..., dir, builtin }]
    readonly property var enabled: settings.enabledPlugins
        .map(id => plugins.find(p => p.id === id)).filter(p => !!p)
    readonly property var barPlugins: enabled.filter(p => !!p.bar)
    readonly property var controlCenterPlugins: enabled.filter(p => !!p.controlCenter)

    function isEnabled(id) { return settings.enabledPlugins.includes(id); }
    function setEnabled(id, on) {
        const list = settings.enabledPlugins.filter(x => x !== id);
        if (on) list.push(id);
        settings.enabledPlugins = list;
    }
    function url(p, file) { return "file://" + p.dir + "/" + file; }

    function rescan() { scanner.running = true; }
    Component.onCompleted: rescan()

    // Prints "<dir>\t<manifest json on one line>" per plugin; user plugins
    // with the same id override built-in ones.
    Process {
        id: scanner
        command: ["sh", "-c",
            "mkdir -p \"$2\"; for base in \"$1\" \"$2\"; do for m in \"$base\"/*/manifest.json; do " +
            "[ -f \"$m\" ] && printf '%s\\t%s\\n' \"$(dirname \"$m\")\" \"$(tr -d '\\n' < \"$m\")\"; done; done",
            "sh", root.builtinDir, root.userDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};
                for (const line of text.split("\n")) {
                    const tab = line.indexOf("\t");
                    if (tab < 0) continue;
                    const dir = line.slice(0, tab);
                    let m;
                    try { m = JSON.parse(line.slice(tab + 1)); } catch (e) { console.warn("plugin manifest invalid:", dir); continue; }
                    if (!m.id || !m.name) { console.warn("plugin manifest needs id and name:", dir); continue; }
                    found[m.id] = {
                        id: m.id, name: m.name, description: m.description || "", version: m.version || "",
                        author: m.author || "", icon: m.icon || "extension",
                        bar: m.bar || "", controlCenter: m.controlCenter || "",
                        dir, builtin: dir.startsWith(root.builtinDir),
                    };
                }
                root.plugins = Object.values(found).sort((a, b) => a.name.localeCompare(b.name));
                // Each plugin gets a data folder (api.dataDir).
                Quickshell.execDetached(["mkdir", "-p"].concat(root.plugins.map(p => root.api.dataDir(p.id))));
            }
        }
    }

    function openUserDir() { Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && xdg-open \"$1\"", "sh", userDir]); }
}
