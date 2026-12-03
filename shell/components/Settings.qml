import QtQuick
import Quickshell
import Quickshell.Io

// User settings: ~/.config/myshell/settings.json (shell) and
// ~/.config/myshell/niri.kdl (compositor; included by /etc/niri/config.kdl
// and live-reloaded by niri). Change a property and it is saved.
Item {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.config/myshell"
    property bool loaded: false

    // Exposed settings (aliases into the JSON adapter).
    property alias accent: cfg.accent
    property alias palette: cfg.palette
    property alias seed: cfg.seed
    property alias dockSize: cfg.dockSize
    property alias dockMagnify: cfg.dockMagnify
    property alias dockBehavior: cfg.dockBehavior            // "smart" | "always" | "autohide"
    property alias lockAfterMin: cfg.lockAfterMin            // 0 = never
    property alias displayOffAfterMin: cfg.displayOffAfterMin
    property alias suspendAfterMin: cfg.suspendAfterMin      // on battery
    property alias keyboardLayouts: cfg.keyboardLayouts      // e.g. ["us", "ro:std"] (layout[:variant]); first is the default
    property alias layoutSwitchKey: cfg.layoutSwitchKey      // "super-space" | "alt-shift" | "caps"
    property alias layoutPerWindow: cfg.layoutPerWindow      // remember the layout per window
    property alias tapToClick: cfg.tapToClick
    property alias naturalScroll: cfg.naturalScroll
    property alias disableWhileTyping: cfg.disableWhileTyping
    property alias clickMethod: cfg.clickMethod           // clickfinger (two-finger click) | button-areas
    property alias scrollSpeed: cfg.scrollSpeed
    property alias pointerSpeed: cfg.pointerSpeed            // -1..1
    property alias outputs: cfg.outputs                      // { name: { mode: "WxH@R", scale: n } }
    property alias locationName: cfg.locationName            // "" = no location
    property alias latitude: cfg.latitude
    property alias longitude: cfg.longitude
    property alias temperatureUnit: cfg.temperatureUnit      // "celsius" | "fahrenheit"
    property alias nightLight: cfg.nightLight                // sunset -> sunrise
    property alias nightLightTemp: cfg.nightLightTemp        // Kelvin at night
    property alias timeOfDay: cfg.timeOfDay                  // wallpaper follows the sun
    property alias servers: cfg.servers                      // recent "Connect to Server" URLs
    property alias uiFont: cfg.uiFont
    property alias monoFont: cfg.monoFont
    property alias monoSize: cfg.monoSize
    property alias enabledPlugins: cfg.enabledPlugins         // plugin ids, in bar order
    property alias autoPowerSaver: cfg.autoPowerSaver         // Power Saver below 20% on battery
    property alias iconTheme: cfg.iconTheme                   // papirus | whitesur | colloid | tela
    property alias setupDone: cfg.setupDone                   // first-run "Welcome" finished or skipped
    // The shell itself only picks up a new icon theme when it restarts.
    property string shellIconTheme: ""                        // what this shell instance started with
    property string appliedIconTheme: ""                      // last resolved theme name
    signal iconThemeApplied(string name)

    // Fonts -> fontconfig, GTK and the terminal (scripts/apply-fonts.sh).
    Process { id: fontJob }
    Timer {
        id: fontApply
        interval: 300
        onTriggered: {
            fontJob.command = ["sh", Quickshell.shellDir + "/scripts/apply-fonts.sh", root.uiFont, root.monoFont, String(root.monoSize)];
            fontJob.running = true;
        }
    }
    function applyFonts() { if (loaded) fontApply.restart(); }
    onUiFontChanged: applyFonts()
    onMonoFontChanged: applyFonts()
    onMonoSizeChanged: applyFonts()

    readonly property var paletteColors: Palettes.byId(palette).colors

    // Icons: theme + folder colour following the wallpaper palette.
    readonly property string iconKey: iconTheme + ":" + palette
    property string appliedIconKey: ""
    Process {
        id: iconJob
        stdout: StdioCollector {
            onStreamFinished: { const n = text.trim(); if (n) { root.appliedIconTheme = n; root.iconThemeApplied(n); } }
        }
        onExited: code => { if (code !== 0) console.warn("apply-icons.sh failed:", code); }
    }
    function applyIcons() {
        if (!loaded || iconKey === appliedIconKey || iconJob.running) return;
        appliedIconKey = iconKey;
        iconJob.command = ["sh", Quickshell.shellDir + "/scripts/apply-icons.sh", iconTheme, palette];
        iconJob.running = true;
    }
    onIconKeyChanged: applyIcons()
    onLoadedChanged: applyIcons()
    Component.onCompleted: shellIconTheme = Quickshell.env("QS_ICON_THEME") || "Papirus-Dark"

    function setOutput(name, key, value) {
        const all = JSON.parse(JSON.stringify(outputs || {}));
        all[name] = Object.assign({}, all[name] || {}, { [key]: value });
        outputs = all;
    }

    // ---- storage ----------------------------------------------------------
    Process {
        running: true
        command: ["mkdir", "-p", root.dir]
        onExited: file.path = root.dir + "/settings.json"
    }
    FileView {
        id: file
        watchChanges: true
        // Reload only for outside edits. Our own write also fires fileChanged,
        // and reloading then would overwrite properties changed in between
        // (e.g. latitude reverting while longitude is being set).
        property real lastWrite: 0
        onFileChanged: if (Date.now() - lastWrite > 1500) reload()
        onAdapterUpdated: { lastWrite = Date.now(); writeAdapter(); }
        onLoaded: { root.loaded = true; root.writeNiri(); }
        onLoadFailed: err => {
            if (err === FileViewError.FileNotFound) { writeAdapter(); root.loaded = true; root.writeNiri(); }
        }
        JsonAdapter {
            id: cfg
            property string accent: "#9fb4ff"
            property string palette: "dusk"
            property real seed: 0.37
            property int dockSize: 48
            property bool dockMagnify: true
            property string dockBehavior: "smart"
            property int lockAfterMin: 5
            property int displayOffAfterMin: 6
            property int suspendAfterMin: 15
            property list<string> keyboardLayouts: ["us"]
            property string layoutSwitchKey: "super-space"
            property bool layoutPerWindow: false
            property bool tapToClick: true
            property bool naturalScroll: true
            property bool disableWhileTyping: true
            property string clickMethod: "clickfinger"
            property real scrollSpeed: 1.0
            property real pointerSpeed: 0
            property var outputs: ({})
            property string locationName: ""
            property real latitude: 0
            property real longitude: 0
            property string temperatureUnit: "celsius"
            property bool nightLight: false
            property int nightLightTemp: 4000
            property bool timeOfDay: true
            property list<string> servers: []
            property string uiFont: "Inter"
            property string monoFont: "JetBrains Mono"
            property int monoSize: 11
            property list<string> enabledPlugins: []
            property bool autoPowerSaver: true
            property string iconTheme: "papirus"
            property bool setupDone: false
        }
    }

    // ---- compositor settings -> niri.kdl ------------------------------------
    function kdl() {
        const L = ["// Generated by myshell Settings. Changes here will be overwritten.", ""];
        L.push("input {");
        const layouts = keyboardLayouts.length ? keyboardLayouts : ["us"];
        const variants = layouts.map(l => l.split(":")[1] || "");
        const options = layouts.length > 1 ? ({ "alt-shift": "grp:alt_shift_toggle", "caps": "grp:caps_toggle" })[layoutSwitchKey] : "";
        L.push("    keyboard {");
        L.push("        xkb {");
        L.push("            layout \"" + layouts.map(l => l.split(":")[0]).join(",") + "\"");
        if (variants.some(v => v)) L.push("            variant \"" + variants.join(",") + "\"");
        if (options) L.push("            options \"" + options + "\"");
        L.push("        }");
        L.push("        track-layout \"" + (layoutPerWindow ? "window" : "global") + "\"");
        L.push("    }");
        L.push("    touchpad {");
        if (tapToClick) L.push("        tap");
        if (naturalScroll) L.push("        natural-scroll");
        if (disableWhileTyping) L.push("        dwt");
        L.push("        click-method \"" + (clickMethod === "button-areas" ? "button-areas" : "clickfinger") + "\"");
        L.push("        scroll-factor " + Number(scrollSpeed).toFixed(2));
        L.push("        accel-speed " + pointerSpeed.toFixed(2));
        L.push("    }");
        L.push("    mouse {");
        L.push("        accel-speed " + pointerSpeed.toFixed(2));
        L.push("    }");
        L.push("}");
        // Programs started by niri (keybinds, autostart) see Flatpak apps and
        // their icons without needing a re-login after Flatpak is installed.
        const home = Quickshell.env("HOME");
        L.push("", "environment {",
               "    XDG_DATA_DIRS \"" + home + "/.local/share/flatpak/exports/share:/var/lib/flatpak/exports/share:/usr/local/share:/usr/share\"",
               "}");
        L.push("", "layout {", "    focus-ring {", "        active-color \"" + accent + "\"", "    }", "}");
        L.push("", "recent-windows {", "    highlight {", "        active-color \"" + accent + "\"", "    }", "}");
        // Overview backdrop: the wallpaper's session dark tone.
        const d = paletteColors[3].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
        L.push("", "overview {", "    backdrop-color \"#" + d + "\"", "}");
        for (const name in outputs) {
            const o = outputs[name];
            L.push("", "output \"" + name + "\" {");
            if (o.off) L.push("    off");
            if (o.mode) L.push("    mode \"" + o.mode + "\"");
            if (o.scale) L.push("    scale " + Number(o.scale).toFixed(2));
            if (o.transform && o.transform !== "normal") L.push("    transform \"" + o.transform + "\"");
            if (o.position) L.push("    position x=" + Math.round(o.position.x) + " y=" + Math.round(o.position.y));
            L.push("}");
        }
        if (keyboardLayouts.length > 1 && layoutSwitchKey === "super-space") {
            L.push("", "binds {");
            L.push("    Mod+Space hotkey-overlay-title=\"Next Keyboard Layout\" { switch-layout \"next\"; }");
            L.push("}");
        }
        return L.join("\n") + "\n";
    }
    function writeNiri() { if (loaded) niriWrite.restart(); }
    Timer {
        id: niriWrite
        interval: 250
        onTriggered: niriFile.setText(root.kdl())
    }
    FileView {
        id: niriFile
        path: root.dir + "/niri.kdl"
        printErrors: false
    }
    onAccentChanged: writeNiri()
    onPaletteChanged: writeNiri()
    onKeyboardLayoutsChanged: writeNiri()
    onLayoutSwitchKeyChanged: writeNiri()
    onLayoutPerWindowChanged: writeNiri()
    onTapToClickChanged: writeNiri()
    onNaturalScrollChanged: writeNiri()
    onPointerSpeedChanged: writeNiri()
    onOutputsChanged: writeNiri()
}
