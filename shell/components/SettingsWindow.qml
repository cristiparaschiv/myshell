import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// "System Settings": sidebar + pages. Every control writes straight into the
// Settings service, which persists it and (for niri options) live-applies it.
FloatingWindow {
    id: win

    required property var settings
    property var theme
    property bool canSleep: false
    property var plugins                     // PluginManager
    signal shortcutsRequested()
    property int page: 0

    // show(), show(index) or show("Printers")
    function show(which) {
        if (typeof which === "string") { const i = pages.findIndex(p => p.label === which); if (i >= 0) page = i; }
        else if (which !== undefined && which >= 0 && which < pages.length) page = which;
        // Closing from the compositor (titlebar/Mod+Q) unmaps the window but
        // can leave `visible` true; cycle it so a new window is always created.
        visible = false;
        visible = true;
    }

    title: "System Settings"
    visible: false
    implicitWidth: 880
    implicitHeight: 600
    minimumSize: Qt.size(760, 480)
    color: "#151827"

    readonly property var pages: [
        // keywords: what the launcher matches to offer the page
        { icon: "palette", label: "Appearance", keywords: "theme accent wallpaper fonts icons dock" },
        { icon: "monitor", label: "Displays", keywords: "monitor screen resolution scale rotation arrange night light" },
        { icon: "keyboard", label: "Keyboard & Mouse", keywords: "layout language touchpad mouse trackpad gestures" },
        { icon: "print", label: "Printers", keywords: "printer print scanner" },
        { icon: "battery_charging_full", label: "Power & Lock", keywords: "battery sleep idle power mode" },
        { icon: "location_on", label: "Location & Weather", keywords: "weather city" },
        { icon: "apps", label: "Default Apps", keywords: "default browser email open with file types" },
        { icon: "extension", label: "Plugins", keywords: "extensions widgets" },
        { icon: "backup", label: "Backups", keywords: "backup restore time machine deja dup" },
        { icon: "account_circle", label: "Users", keywords: "avatar picture account" },
        { icon: "info", label: "About", keywords: "system info version" },
    ]

    // ---- shared pieces -------------------------------------------------------
    component Card: Rectangle {
        default property alias content: inner.data
        property string heading: ""
        width: parent ? parent.width : 0
        implicitHeight: inner.implicitHeight + (heading ? 44 : 16)
        radius: 12
        color: Qt.rgba(1, 1, 1, 0.05)
        border.color: Qt.rgba(1, 1, 1, 0.06)
        Text {
            visible: parent.heading !== ""
            x: 16; y: 14
            text: parent.heading
            color: win.theme.textDim
            font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold }
        }
        Column {
            id: inner
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: parent.heading ? 36 : 8 }
        }
    }
    component SettingRow: Item {
        default property alias control: holder.data
        property string label: ""
        property string hint: ""
        width: parent ? parent.width : 0
        implicitHeight: Math.max(48, labels.implicitHeight + 20, holder.childrenRect.height + 16)
        Column {
            id: labels
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter; right: holder.left; rightMargin: 12 }
            Text {
                width: parent.width
                text: parent.parent.label
                elide: Text.ElideRight
                color: win.theme.text
                font { family: win.theme.font; pixelSize: 13 }
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: parent.parent.hint
                wrapMode: Text.Wrap
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 11 }
            }
        }
        Item {
            id: holder
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            width: childrenRect.width
            height: childrenRect.height
        }
    }
    component PageTitle: Text {
        color: win.theme.text
        font { family: win.theme.font; pixelSize: 22; weight: Font.DemiBold }
        bottomPadding: 6
    }
    component PillButton: Rectangle {
        id: pill
        property string text: ""
        property bool primary: false
        property bool danger: false
        property bool busy: false
        signal clicked()
        width: pillLabel.implicitWidth + 24; height: 28; radius: 8
        opacity: enabled ? 1 : 0.5
        color: primary ? win.theme.accent
             : danger ? Qt.rgba(0.95, 0.45, 0.45, pillHover.hovered ? 0.32 : 0.22)
             : Qt.rgba(1, 1, 1, pillHover.hovered ? 0.14 : 0.08)
        Text {
            id: pillLabel
            anchors.centerIn: parent
            text: pill.busy ? "…" : pill.text
            color: pill.primary ? "#0b0e1c" : pill.danger ? "#ffb4b4" : win.theme.text
            font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold }
        }
        HoverHandler { id: pillHover; cursorShape: Qt.PointingHandCursor }
        TapHandler { enabled: !pill.busy; onTapped: pill.clicked() }
    }

    // ---- layout ----------------------------------------------------------------
    Rectangle {
        id: sidebar
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 220
        color: "#101320"

        Column {
            anchors { fill: parent; margins: 12; topMargin: 18 }
            spacing: 2
            Repeater {
                model: win.pages
                Rectangle {
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: 36
                    radius: 8
                    color: win.page === index ? Qt.rgba(1, 1, 1, 0.12) : (sh.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                    Row {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 10
                        Rectangle {
                            width: 24; height: 24; radius: 6
                            color: win.theme.accent
                            Text {
                                anchors.centerIn: parent
                                text: modelData.icon
                                color: "#0b0e1c"
                                font { family: win.theme.iconFont; pixelSize: 16 }
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: win.theme.text
                            font { family: win.theme.font; pixelSize: 13; weight: win.page === index ? Font.DemiBold : Font.Normal }
                        }
                    }
                    HoverHandler { id: sh }
                    TapHandler { onTapped: win.page = index }
                }
            }
        }
    }

    Flickable {
        anchors { left: sidebar.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        contentHeight: pageLoader.height + 56
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Loader {
            id: pageLoader
            x: 28; y: 24
            width: parent.width - 56
            sourceComponent: ({
                "Appearance": appearancePage, "Displays": displaysPage, "Keyboard & Mouse": inputPage, "Printers": printersPage,
                "Power & Lock": powerPage, "Location & Weather": locationPage, "Default Apps": defaultAppsPage,
                "Plugins": pluginsPage, "Backups": backupsPage, "Users": usersPage, "About": aboutPage,
            })[win.pages[win.page].label]
        }
    }

    // ---- Appearance ------------------------------------------------------------
    Component {
        id: appearancePage
        Column {
            spacing: 14
            PageTitle { text: "Appearance" }

            Card {
                heading: "ACCENT COLOUR"
                Row {
                    x: 16; spacing: 12; bottomPadding: 14
                    Repeater {
                        model: Palettes.accents
                        Rectangle {
                            required property string modelData
                            width: 28; height: 28; radius: 14
                            color: modelData
                            border.color: "white"
                            border.width: win.settings.accent === modelData ? 2 : 0
                            TapHandler { onTapped: win.settings.accent = modelData }
                        }
                    }
                }
            }

            Card {
                heading: "WALLPAPER"
                Flow {
                    x: 16; width: parent.width - 32; spacing: 12; bottomPadding: 8
                    Repeater {
                        model: Palettes.presets
                        Column {
                            required property var modelData
                            spacing: 6
                            Rectangle {
                                width: 132; height: 82; radius: 10
                                color: "black"
                                clip: true
                                border.color: win.settings.palette === modelData.id ? win.theme.accent : Qt.rgba(1, 1, 1, 0.1)
                                border.width: win.settings.palette === modelData.id ? 2 : 1
                                Wallpaper {
                                    anchors { fill: parent; margins: 2 }
                                    palette: modelData.colors
                                    seed: win.settings.seed
                                    progress: 1
                                    live: false
                                    baseTime: 1200
                                    renderScale: 1
                                }
                                TapHandler { onTapped: win.settings.palette = modelData.id }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.name
                                color: win.theme.text
                                font { family: win.theme.font; pixelSize: 12 }
                            }
                        }
                    }
                }
                SettingRow {
                    label: "Follow the time of day"
                    hint: "Darker at night, warmer around sunrise and sunset."
                    UiSwitch { theme: win.theme; checked: win.settings.timeOfDay; onToggled: c => win.settings.timeOfDay = c }
                }
                SettingRow {
                    label: "Pattern"
                    hint: "Generate a new arrangement of the same colours."
                    Rectangle {
                        width: 120; height: 30; radius: 8
                        color: ph.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                        Text { anchors.centerIn: parent; text: "New pattern"; color: win.theme.text; font { family: win.theme.font; pixelSize: 13 } }
                        HoverHandler { id: ph }
                        TapHandler { onTapped: win.settings.seed = Math.round(Math.random() * 1000) / 1000 }
                    }
                }
            }

            Card {
                id: iconsCard
                heading: "ICONS"
                readonly property var themes: [
                    { id: "papirus", name: "Papirus", dir: "Papirus-Dark" },
                    { id: "whitesur", name: "WhiteSur", dir: "WhiteSur-dark" },
                    { id: "colloid", name: "Colloid", dir: "Colloid-Dark" },
                    { id: "tela", name: "Tela Circle", dir: "Tela-circle-dark" },
                ]
                // Preview icons per theme, found on disk: { dir: [paths…] }
                property var previews: ({})
                Process {
                    running: true
                    command: ["sh", "-c",
                        "for t in Papirus-Dark WhiteSur-dark Colloid-Dark Tela-circle-dark; do printf '%s' \"$t\"; " +
                        "for i in folder utilities-terminal firefox system-file-manager preferences-system; do " +
                        "p=$(find /usr/share/icons/$t /usr/share/icons/${t%-[Dd]ark} -name \"$i.svg\" 2>/dev/null | grep -E '/(48|64|scalable|apps|places)' | head -1); printf '\\t%s' \"$p\"; done; echo; done"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            const o = {};
                            for (const l of text.split("\n")) { const f = l.split("\t"); if (f[0]) o[f[0]] = f.slice(1); }
                            iconsCard.previews = o;
                        }
                    }
                }
                Flow {
                    x: 16; width: parent.width - 32; spacing: 10; bottomPadding: 8
                    Repeater {
                        model: iconsCard.themes
                        Rectangle {
                            required property var modelData
                            readonly property bool on: win.settings.iconTheme === modelData.id
                            width: (parent.width - 30) / 4; height: 86; radius: 12
                            color: on ? Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.16) : Qt.rgba(1, 1, 1, ih.hovered ? 0.08 : 0.04)
                            border.color: on ? win.theme.accent : Qt.rgba(1, 1, 1, 0.08)
                            border.width: on ? 2 : 1
                            Row {
                                anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
                                spacing: 4
                                Repeater {
                                    model: (iconsCard.previews[modelData.dir] || []).filter(p => p)
                                    Image {
                                        required property string modelData
                                        width: 26; height: 26
                                        source: "file://" + modelData
                                        sourceSize: Qt.size(52, 52)
                                        smooth: true; mipmap: true
                                    }
                                }
                            }
                            Text {
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
                                text: modelData.name
                                color: win.theme.text
                                font { family: win.theme.font; pixelSize: 12; weight: parent.on ? Font.DemiBold : Font.Normal }
                            }
                            HoverHandler { id: ih; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: win.settings.iconTheme = modelData.id }
                        }
                    }
                }
                Text {
                    x: 16; width: parent.width - 32; bottomPadding: 6
                    wrapMode: Text.Wrap
                    text: "Folder colours follow the wallpaper. Apps update right away."
                    color: win.theme.textDim
                    font { family: win.theme.font; pixelSize: 11 }
                }
                // The shell's own icons (dock, launcher) need a quick restart.
                SettingRow {
                    visible: win.settings.appliedIconTheme !== "" && win.settings.appliedIconTheme !== win.settings.shellIconTheme
                    label: "Dock and launcher icons"
                    hint: "Restart the shell (about a second) to use the new icons there too."
                    Rectangle {
                        width: an.implicitWidth + 26; height: 30; radius: 8
                        color: win.theme.accent
                        Text { id: an; anchors.centerIn: parent; text: "Apply now"; color: "#0b0e1c"; font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold } }
                        // Run the restart in its own user unit: the shell's own unit gets stopped
                        // during the restart, which would otherwise take the script down with it.
                        TapHandler { onTapped: Quickshell.execDetached(["systemd-run", "--user", "--quiet", "--collect", "--unit=myshell-restart-" + Date.now(),
                                                                         "sh", Quickshell.shellDir + "/scripts/restart-shell.sh"]) }
                    }
                }
            }

            Card {
                id: fontsCard
                heading: "FONTS"
                // The curated choices, minus any not installed (some come from
                // optional Debian sections). The current choice always stays listed.
                readonly property var allUi: ["Inter", "IBM Plex Sans", "Source Sans 3", "Ubuntu", "Cantarell", "Atkinson Hyperlegible", "Noto Sans"]
                readonly property var allMono: ["JetBrains Mono", "Fira Code", "Cascadia Code", "IBM Plex Mono", "Hack", "Ubuntu Mono", "Noto Sans Mono"]
                property var installed: null
                Process {
                    running: true
                    command: ["fc-list", ":", "family"]
                    stdout: StdioCollector {
                        onStreamFinished: {
                            const s = {};
                            for (const l of text.split("\n")) for (const f of l.split(",")) if (f.trim()) s[f.trim()] = true;
                            fontsCard.installed = s;
                        }
                    }
                }
                function available(list, current) {
                    return installed ? list.filter(f => installed[f] || f === current) : list;
                }
                readonly property var uiFonts: available(allUi, win.settings.uiFont)
                readonly property var monoFonts: available(allMono, win.settings.monoFont)
                SettingRow {
                    label: "Interface"
                    hint: "The quick brown fox jumps over the lazy dog"
                    UiDropdown {
                        theme: win.theme; window: win
                        value: win.settings.uiFont
                        options: fontsCard.uiFonts.map(f => ({ value: f, label: f }))
                        onPicked: v => win.settings.uiFont = v
                    }
                }
                Text {
                    x: 16; width: parent.width - 32; bottomPadding: 6
                    text: "Aa  The quick brown fox jumps over the lazy dog  0123456789"
                    elide: Text.ElideRight
                    color: win.theme.text
                    font { family: win.settings.uiFont; pixelSize: 16 }
                }
                SettingRow {
                    label: "Terminal"
                    UiDropdown {
                        theme: win.theme; window: win
                        value: win.settings.monoFont
                        options: fontsCard.monoFonts.map(f => ({ value: f, label: f }))
                        onPicked: v => win.settings.monoFont = v
                    }
                }
                SettingRow {
                    label: "Terminal size"
                    UiSegmented {
                        theme: win.theme
                        value: win.settings.monoSize
                        options: [10, 11, 12, 13, 14].map(n => ({ value: n, label: String(n) }))
                        onPicked: v => win.settings.monoSize = v
                    }
                }
                Rectangle {
                    x: 16; width: parent.width - 32; height: monoPreview.implicitHeight + 20; radius: 8
                    color: "#0c0f1c"
                    Text {
                        id: monoPreview
                        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                        text: "~/projects  main ❯ git log --oneline -3   != => -> 0O 1lI"
                        elide: Text.ElideRight
                        color: "#dde2f5"
                        font { family: win.settings.monoFont; pixelSize: Math.round(win.settings.monoSize * 1.333) }
                    }
                }
                Text {
                    x: 16; width: parent.width - 32; topPadding: 6; bottomPadding: 14
                    wrapMode: Text.Wrap
                    text: "Applies to the shell, apps and new terminal windows. Some apps pick up changes after they restart."
                    color: win.theme.textDim
                    font { family: win.theme.font; pixelSize: 11 }
                }
            }

            Card {
                heading: "DOCK"
                SettingRow {
                    label: "Size"
                    Slider {
                        width: 200
                        theme: win.theme
                        icon: "photo_size_select_small"
                        value: (win.settings.dockSize - 32) / 40
                        onMoved: v => win.settings.dockSize = Math.round(32 + v * 40)
                    }
                }
                SettingRow {
                    label: "Magnification"
                    UiSwitch {
                        theme: win.theme
                        checked: win.settings.dockMagnify
                        onToggled: c => win.settings.dockMagnify = c
                    }
                }
                SettingRow {
                    label: "Behaviour"
                    hint: win.settings.dockBehavior === "smart" ? "Hides when a window would cover it."
                        : win.settings.dockBehavior === "always" ? "Always visible; windows make room for it."
                        : "Hidden until the pointer reaches the bottom edge."
                    UiSegmented {
                        theme: win.theme
                        value: win.settings.dockBehavior
                        options: [{ value: "smart", label: "Smart" }, { value: "always", label: "Always" }, { value: "autohide", label: "Auto-hide" }]
                        onPicked: v => win.settings.dockBehavior = v
                    }
                }
            }
        }
    }

    // ---- Displays ------------------------------------------------------------
    Component {
        id: displaysPage
        Column {
            id: dp
            spacing: 14
            property var outputs: ({})
            Process {
                id: outputsReader
                running: true
                command: ["niri", "msg", "--json", "outputs"]
                stdout: StdioCollector { onStreamFinished: { try { dp.outputs = JSON.parse(text); } catch (e) { dp.outputs = ({}); } } }
            }
            PageTitle { text: "Displays" }
            // Re-read niri's layout shortly after a change (applies live).
            function reload() { reloadTimer.restart(); }
            Timer { id: reloadTimer; interval: 700; onTriggered: outputsReader.running = true }

            // ---- arrangement canvas ----
            Card {
                heading: "ARRANGEMENT"
                Item {
                    id: canvas
                    width: parent.width; height: 230
                    readonly property var outs: Object.keys(dp.outputs).map(n => ({ name: n, o: dp.outputs[n] }))
                        .filter(x => x.o.logical)
                    readonly property var bounds: {
                        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
                        for (const { o } of outs) {
                            const l = o.logical;
                            x0 = Math.min(x0, l.x); y0 = Math.min(y0, l.y);
                            x1 = Math.max(x1, l.x + l.width); y1 = Math.max(y1, l.y + l.height);
                        }
                        return outs.length ? { x0, y0, w: x1 - x0, h: y1 - y0 } : { x0: 0, y0: 0, w: 1, h: 1 };
                    }
                    // Leave room around the layout so screens can be dragged to any side.
                    readonly property real k: Math.min((width - 40) / (bounds.w * 1.6), (height - 30) / (bounds.h * 1.6))
                    readonly property real ox: (width - bounds.w * k) / 2
                    readonly property real oy: (height - bounds.h * k) / 2

                    // Snap a dragged screen edge-to-edge to its nearest neighbour.
                    function snap(name, x, y, w, h) {
                        let best = null, bestD = 1e18;
                        for (const { name: n, o } of outs) {
                            if (n === name) continue;
                            const l = o.logical;
                            const xs = [l.x - w, l.x + l.width], ys = [l.y - h, l.y + l.height];
                            const alignY = [l.y, l.y + (l.height - h) / 2, l.y + l.height - h];
                            const alignX = [l.x, l.x + (l.width - w) / 2, l.x + l.width - w];
                            for (const cx of xs) for (const cy of alignY) { const d = (cx - x) ** 2 + (cy - y) ** 2; if (d < bestD) { bestD = d; best = { x: cx, y: cy }; } }
                            for (const cy of ys) for (const cx of alignX) { const d = (cx - x) ** 2 + (cy - y) ** 2; if (d < bestD) { bestD = d; best = { x: cx, y: cy }; } }
                        }
                        return best || { x, y };
                    }

                    Repeater {
                        model: canvas.outs
                        Rectangle {
                            id: screenRect
                            required property var modelData
                            readonly property var l: modelData.o.logical
                            x: canvas.ox + (l.x - canvas.bounds.x0) * canvas.k
                            y: canvas.oy + (l.y - canvas.bounds.y0) * canvas.k
                            width: l.width * canvas.k
                            height: l.height * canvas.k
                            radius: 8
                            color: drag.active ? Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.35)
                                               : Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.18)
                            border.color: win.theme.accent
                            border.width: 1.5
                            Column {
                                anchors.centerIn: parent
                                Text { anchors.horizontalCenter: parent.horizontalCenter; text: screenRect.modelData.name; color: win.theme.text; font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold } }
                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: (screenRect.modelData.o.modes[screenRect.modelData.o.current_mode] || {}).width + " × " + (screenRect.modelData.o.modes[screenRect.modelData.o.current_mode] || {}).height
                                    color: win.theme.textDim
                                    font { family: win.theme.font; pixelSize: 10 }
                                }
                            }
                            DragHandler {
                                id: drag
                                enabled: canvas.outs.length > 1
                                onActiveChanged: if (!active) {
                                    // Back to logical coordinates, snap, save (niri applies it).
                                    const lx = (screenRect.x - canvas.ox) / canvas.k + canvas.bounds.x0;
                                    const ly = (screenRect.y - canvas.oy) / canvas.k + canvas.bounds.y0;
                                    const p = canvas.snap(screenRect.modelData.name, lx, ly, screenRect.l.width, screenRect.l.height);
                                    win.settings.setOutput(screenRect.modelData.name, "position", { x: Math.round(p.x), y: Math.round(p.y) });
                                    dp.reload();
                                }
                            }
                        }
                    }
                    Text {
                        visible: canvas.outs.length < 2
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                        text: "Connect another display to arrange them side by side."
                        color: win.theme.textDim
                        font { family: win.theme.font; pixelSize: 11 }
                    }
                }
            }
            Card {
                heading: "NIGHT LIGHT"
                SettingRow {
                    label: "Night Light"
                    hint: win.settings.locationName ? "From sunset to sunrise in " + win.settings.locationName + "."
                                                    : "From 20:00 to 07:00. Set a location to follow sunset and sunrise."
                    UiSwitch { theme: win.theme; checked: win.settings.nightLight; onToggled: c => win.settings.nightLight = c }
                }
                SettingRow {
                    label: "Warmth"
                    Slider {
                        width: 200
                        theme: win.theme
                        icon: "nights_stay"
                        // 5500 K (subtle) .. 2700 K (very warm)
                        value: (5500 - win.settings.nightLightTemp) / 2800
                        onMoved: v => win.settings.nightLightTemp = Math.round((5500 - v * 2800) / 100) * 100
                    }
                }
            }
            Repeater {
                model: Object.keys(dp.outputs)
                Card {
                    id: oc
                    required property string modelData
                    readonly property var out: dp.outputs[modelData]
                    readonly property var modes: {
                        // One entry per resolution (highest refresh), plus the current mode.
                        const best = {};
                        out.modes.forEach((m, i) => {
                            const k = m.width + "x" + m.height;
                            if (!best[k] || m.refresh_rate > best[k].refresh_rate || i === out.current_mode) best[k] = m;
                        });
                        return Object.values(best).sort((a, b) => b.width * b.height - a.width * a.height)
                            .map(m => ({ value: m.width + "x" + m.height + "@" + (m.refresh_rate / 1000).toFixed(3),
                                         label: m.width + " × " + m.height + "  ·  " + Math.round(m.refresh_rate / 1000) + " Hz" }));
                    }
                    readonly property var cur: out.current_mode !== null ? out.modes[out.current_mode] : null
                    readonly property var saved: (win.settings.outputs || {})[modelData] || {}
                    heading: (out.make + " " + out.model).trim().toUpperCase() + "  ·  " + modelData
                    SettingRow {
                        label: "Resolution"
                        UiDropdown {
                            theme: win.theme
                            window: win
                            options: oc.modes
                            value: oc.saved.mode || (oc.cur ? oc.cur.width + "x" + oc.cur.height + "@" + (oc.cur.refresh_rate / 1000).toFixed(3) : "")
                            onPicked: v => { win.settings.setOutput(oc.modelData, "mode", v); dp.reload(); }
                        }
                    }
                    SettingRow {
                        label: "Use this display"
                        hint: Object.keys(dp.outputs).length < 2 ? "Your only display stays on." : ""
                        UiSwitch {
                            theme: win.theme
                            checked: !oc.saved.off
                            onToggled: c => {
                                const on = Object.keys(dp.outputs).filter(n => !((win.settings.outputs || {})[n] || {}).off);
                                if (!c && on.length <= 1) return;          // never turn off the last display
                                win.settings.setOutput(oc.modelData, "off", !c);
                                dp.reload();
                            }
                        }
                    }
                    SettingRow {
                        label: "Rotation"
                        UiSegmented {
                            theme: win.theme
                            value: oc.saved.transform || "normal"
                            options: [{ value: "normal", label: "Standard" }, { value: "90", label: "90°" },
                                      { value: "180", label: "180°" }, { value: "270", label: "270°" }]
                            onPicked: v => { win.settings.setOutput(oc.modelData, "transform", v); dp.reload(); }
                        }
                    }
                    SettingRow {
                        label: "Scale"
                        hint: "Larger makes text and controls bigger."
                        UiSegmented {
                            theme: win.theme
                            value: Number(oc.saved.scale || (oc.out.logical ? oc.out.logical.scale : 1)).toFixed(2)
                            options: [1, 1.25, 1.5, 1.75, 2].map(s => ({ value: s.toFixed(2), label: Math.round(s * 100) + "%" }))
                            onPicked: v => { win.settings.setOutput(oc.modelData, "scale", Number(v)); dp.reload(); }
                        }
                    }
                }
            }
        }
    }

    // ---- Keyboard & Mouse -----------------------------------------------------
    Component {
        id: inputPage
        Column {
            id: ip
            spacing: 14
            // All layouts and variants from the system keyboard database:
            // [{ id: "ro" | "ro:std", name: "Romanian (standard)" }]
            property var known: []
            FileView {
                path: "/usr/share/X11/xkb/rules/evdev.lst"
                onLoaded: {
                    const list = [];
                    let section = "";
                    for (const line of text().split("\n")) {
                        if (line.startsWith("!")) { section = line.slice(2).trim(); continue; }
                        const m = line.match(/^  (\S+)\s+(.*)$/);
                        if (!m) continue;
                        if (section === "layout") list.push({ id: m[1], name: m[2] });
                        else if (section === "variant") {
                            const v = m[2].match(/^(\S+): (.*)$/);
                            if (v) list.push({ id: v[1] + ":" + m[1], name: v[2] });
                        }
                    }
                    ip.known = list.sort((a, b) => a.name.localeCompare(b.name));
                }
            }
            function nameOf(id) { const k = known.find(k => k.id === id); return k ? k.name : id; }
            property string layoutQuery: ""
            readonly property var layoutMatches: {
                const q = layoutQuery.trim().toLowerCase();
                if (!q) return [];
                return known.filter(k => !win.settings.keyboardLayouts.includes(k.id)
                        && (k.name.toLowerCase().includes(q) || k.id.split(":")[0] === q)).slice(0, 8);
            }
            function moveLayout(id, toFront) {
                const rest = win.settings.keyboardLayouts.filter(l => l !== id);
                win.settings.keyboardLayouts = toFront ? [id].concat(rest) : rest;
            }
            PageTitle { text: "Keyboard & Mouse" }

            Rectangle {
                width: parent.width; height: 52; radius: 12
                color: ksh.hovered ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(1, 1, 1, 0.05)
                Text {
                    id: kicon
                    anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                    text: "keyboard_command_key"; color: win.theme.accent
                    font { family: win.theme.iconFont; pixelSize: 20 }
                }
                Text {
                    anchors { left: kicon.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    text: "Keyboard Shortcuts"
                    color: win.theme.text
                    font { family: win.theme.font; pixelSize: 13; weight: Font.Medium }
                }
                Text {
                    anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                    text: "Super + Shift + /    ›"
                    color: win.theme.textDim
                    font { family: win.theme.font; pixelSize: 12 }
                }
                HoverHandler { id: ksh; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: win.shortcutsRequested() }
            }

            Card {
                heading: "KEYBOARD LAYOUTS"
                Repeater {
                    model: win.settings.keyboardLayouts
                    SettingRow {
                        required property string modelData
                        required property int index
                        label: ip.nameOf(modelData)
                        hint: index === 0 ? "Default" : ""
                        Row {
                            spacing: 6
                            visible: win.settings.keyboardLayouts.length > 1
                            Rectangle {
                                visible: index > 0
                                width: dl.implicitWidth + 20; height: 28; radius: 8
                                color: dh2.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                                Text { id: dl; anchors.centerIn: parent; text: "Make default"; color: win.theme.text; font { family: win.theme.font; pixelSize: 12 } }
                                HoverHandler { id: dh2 }
                                TapHandler { onTapped: ip.moveLayout(modelData, true) }
                            }
                            Rectangle {
                                width: 28; height: 28; radius: 8
                                color: rh.hovered ? Qt.rgba(1, 0.4, 0.4, 0.25) : Qt.rgba(1, 1, 1, 0.08)
                                Text { anchors.centerIn: parent; text: "close"; color: win.theme.text; font { family: win.theme.iconFont; pixelSize: 16 } }
                                HoverHandler { id: rh }
                                TapHandler { onTapped: ip.moveLayout(modelData, false) }
                            }
                        }
                    }
                }
                // Add: search all layouts and variants.
                Item {
                    width: parent.width; height: 48
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; margins: 16; verticalCenter: parent.verticalCenter }
                        height: 34; radius: 8
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            id: addIcon
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: "add"; color: win.theme.textDim
                            font { family: win.theme.iconFont; pixelSize: 18 }
                        }
                        Text {
                            anchors { left: layoutSearch.left; verticalCenter: parent.verticalCenter }
                            visible: layoutSearch.text === ""
                            text: "Add a layout: type a language or country…"
                            color: win.theme.textDim
                            font: layoutSearch.font
                        }
                        TextInput {
                            id: layoutSearch
                            anchors { left: addIcon.right; leftMargin: 8; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            color: win.theme.text
                            font { family: win.theme.font; pixelSize: 13 }
                            onTextChanged: ip.layoutQuery = text
                            Keys.onEscapePressed: text = ""
                        }
                    }
                }
                Repeater {
                    model: ip.layoutMatches
                    Rectangle {
                        required property var modelData
                        x: 16; width: parent.width - 32; height: 34; radius: 8
                        color: mh.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: modelData.name + "   <font color='#99a0bd'>" + modelData.id.replace(":", " · ") + "</font>"
                            textFormat: Text.StyledText
                            color: win.theme.text
                            font { family: win.theme.font; pixelSize: 13 }
                        }
                        HoverHandler { id: mh; cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                win.settings.keyboardLayouts = win.settings.keyboardLayouts.concat([modelData.id]);
                                layoutSearch.text = "";
                            }
                        }
                    }
                }
                Item { width: 1; height: 8 }
            }

            Card {
                heading: "SWITCHING LAYOUTS"
                visible: win.settings.keyboardLayouts.length > 1
                SettingRow {
                    label: "Shortcut"
                    hint: "Or click the layout in the top bar, or on the lock screen."
                    UiSegmented {
                        theme: win.theme
                        value: win.settings.layoutSwitchKey
                        options: [{ value: "super-space", label: "Super + Space" }, { value: "alt-shift", label: "Alt + Shift" },
                                  { value: "caps", label: "Caps Lock" }]
                        onPicked: v => win.settings.layoutSwitchKey = v
                    }
                }
                SettingRow {
                    label: "Remember layout per window"
                    hint: "Each window keeps the layout you last used in it."
                    UiSwitch { theme: win.theme; checked: win.settings.layoutPerWindow; onToggled: c => win.settings.layoutPerWindow = c }
                }
            }

            Card {
                heading: "TOUCHPAD & MOUSE"
                SettingRow {
                    label: "Tap to click"
                    UiSwitch { theme: win.theme; checked: win.settings.tapToClick; onToggled: c => win.settings.tapToClick = c }
                }
                SettingRow {
                    label: "Natural scrolling"
                    hint: "Content moves with your fingers."
                    UiSwitch { theme: win.theme; checked: win.settings.naturalScroll; onToggled: c => win.settings.naturalScroll = c }
                }
                SettingRow {
                    label: "Right-click"
                    hint: "On a touchpad."
                    UiSegmented {
                        theme: win.theme
                        value: win.settings.clickMethod
                        options: [{ value: "clickfinger", label: "Two-finger click" }, { value: "button-areas", label: "Bottom-right corner" }]
                        onPicked: v => win.settings.clickMethod = v
                    }
                }
                SettingRow {
                    label: "Ignore touchpad while typing"
                    hint: "Stops accidental clicks from your palms."
                    UiSwitch { theme: win.theme; checked: win.settings.disableWhileTyping; onToggled: c => win.settings.disableWhileTyping = c }
                }
                SettingRow {
                    label: "Pointer speed"
                    Slider {
                        width: 200
                        theme: win.theme
                        icon: "speed"
                        value: (win.settings.pointerSpeed + 1) / 2
                        onMoved: v => win.settings.pointerSpeed = Math.round((v * 2 - 1) * 20) / 20
                    }
                }
                SettingRow {
                    label: "Scrolling speed"
                    hint: "Touchpad."
                    Slider {
                        width: 200
                        theme: win.theme
                        icon: "swap_vert"
                        // 0.25x … 2x
                        value: (win.settings.scrollSpeed - 0.25) / 1.75
                        onMoved: v => win.settings.scrollSpeed = Math.round((0.25 + v * 1.75) * 20) / 20
                    }
                }
            }

            Card {
                heading: "GESTURES"
                Repeater {
                    model: [
                        { icon: "swipe_vertical", text: "Switch workspace", how: "Swipe up or down with three fingers" },
                        { icon: "swipe", text: "Move between windows", how: "Swipe left or right with three fingers" },
                        { icon: "grid_view", text: "Overview of all windows", how: "Swipe up with four fingers (down to close)" },
                        { icon: "mouse", text: "With a mouse", how: "Hold Super and drag with the middle button" },
                    ]
                    Item {
                        required property var modelData
                        width: parent.width; height: 52
                        Rectangle {
                            id: gIcon
                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                            width: 34; height: 34; radius: 10
                            color: Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.16)
                            Text { anchors.centerIn: parent; text: modelData.icon; color: win.theme.accent; font { family: win.theme.iconFont; pixelSize: 20 } }
                        }
                        Column {
                            anchors { left: gIcon.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            Text { text: modelData.text; color: win.theme.text; font { family: win.theme.font; pixelSize: 13 } }
                            Text { text: modelData.how; color: win.theme.textDim; font { family: win.theme.font; pixelSize: 11 } }
                        }
                    }
                }
                Item { width: 1; height: 6 }
            }
        }
    }

    // ---- Printers -------------------------------------------------------------------
    Component {
        id: printersPage
        Column {
            id: pr
            spacing: 14
            property var printers: []
            property var nearby: []
            property bool searching: false
            property string message: ""
            property string busy: ""                 // printer name / uri being worked on
            property string confirmRemove: ""
            readonly property string helper: Quickshell.shellDir + "/scripts/printers.py"
            function refresh() { if (!lister.running) lister.running = true; }
            function search() { if (finder.running) return; searching = true; finder.running = true; }
            function act(args, key) {
                if (actor.running) return;
                busy = key; message = "";
                actor.command = ["python3", "-I", helper].concat(args);
                actor.running = true;
            }
            Component.onCompleted: { refresh(); search(); }
            Timer { interval: 4000; running: true; repeat: true; onTriggered: pr.refresh() }
            Timer { interval: 30000; running: true; repeat: true; onTriggered: pr.search() }
            Process {
                id: lister
                command: ["python3", "-I", pr.helper, "list"]
                stdout: StdioCollector { onStreamFinished: { try { pr.printers = JSON.parse(text); } catch (e) {} } }
            }
            Process {
                id: finder
                command: ["python3", "-I", pr.helper, "discover"]
                stdout: StdioCollector {
                    onStreamFinished: { try { pr.nearby = JSON.parse(text); } catch (e) { pr.nearby = []; } pr.searching = false; }
                }
            }
            Process {
                id: actor
                stderr: StdioCollector { onStreamFinished: if (text.trim()) pr.message = text.trim().split("\n")[0] }
                onExited: { pr.busy = ""; pr.confirmRemove = ""; pr.refresh(); pr.search(); }
            }

            PageTitle { text: "Printers" }

            Card {
                // Empty state
                Item {
                    visible: pr.printers.length === 0
                    width: parent.width; height: 76
                    Text {
                        id: noPrIcon
                        anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                        text: "print"; color: win.theme.textDim
                        font { family: win.theme.iconFont; pixelSize: 30 }
                    }
                    Column {
                        anchors { left: noPrIcon.right; leftMargin: 14; right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        Text { text: "No printers added"; color: win.theme.text; font { family: win.theme.font; pixelSize: 14; weight: Font.DemiBold } }
                        Text {
                            width: parent.width; wrapMode: Text.Wrap
                            text: "Printers on your network work from any app's Print dialog. Add one below to keep it, set it as the default, or print a test page."
                            color: win.theme.textDim; font { family: win.theme.font; pixelSize: 11 }
                        }
                    }
                }
                Repeater {
                    model: pr.printers
                    Item {
                        id: prRow
                        required property var modelData
                        readonly property var p: modelData
                        width: parent.width; height: 72
                        Rectangle {
                            id: prIcon
                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                            width: 40; height: 40; radius: 12
                            color: Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.16)
                            Text { anchors.centerIn: parent; text: "print"; color: win.theme.accent; font { family: win.theme.iconFont; pixelSize: 22 } }
                        }
                        Column {
                            anchors { left: prIcon.right; leftMargin: 12; right: prActions.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: prRow.p.info; color: win.theme.text
                                font { family: win.theme.font; pixelSize: 13; weight: Font.DemiBold }
                            }
                            Text {
                                width: parent.width; elide: Text.ElideRight
                                text: [({ idle: "Ready", printing: "Printing", paused: "Paused" })[prRow.p.state] || prRow.p.state,
                                       prRow.p.default ? "Default" : "",
                                       prRow.p.jobs ? prRow.p.jobs + (prRow.p.jobs === 1 ? " job" : " jobs") + " waiting" : "",
                                       prRow.p.location].filter(x => x).join("  ·  ")
                                color: prRow.p.state === "paused" ? "#f0cf8a" : win.theme.textDim
                                font { family: win.theme.font; pixelSize: 11 }
                            }
                        }
                        Row {
                            id: prActions
                            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                            spacing: 6
                            PillButton { visible: !prRow.p.default; text: "Make Default"; busy: pr.busy === prRow.p.name + ":default"
                                         onClicked: pr.act(["default", prRow.p.name], prRow.p.name + ":default") }
                            PillButton { text: "Test Page"; busy: pr.busy === prRow.p.name + ":test"
                                         onClicked: pr.act(["test", prRow.p.name], prRow.p.name + ":test") }
                            PillButton { text: "Queue…"
                                         onClicked: Quickshell.execDetached(["system-config-printer", "--show-jobs", prRow.p.name]) }
                            PillButton {
                                danger: true
                                text: pr.confirmRemove === prRow.p.name ? "Confirm" : "Remove"
                                busy: pr.busy === prRow.p.name + ":remove"
                                onClicked: {
                                    if (pr.confirmRemove !== prRow.p.name) { pr.confirmRemove = prRow.p.name; return; }
                                    pr.act(["remove", prRow.p.name], prRow.p.name + ":remove");
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: pr.message !== ""
                width: parent.width; wrapMode: Text.Wrap
                text: pr.message; color: "#ffb4b4"
                font { family: win.theme.font; pixelSize: 12 }
            }

            Card {
                heading: "NEARBY"
                Item {
                    width: parent.width; height: 40
                    visible: pr.nearby.length === 0
                    Text {
                        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                        text: pr.searching ? "Looking for printers…" : "No other printers found on your network or USB."
                        color: win.theme.textDim
                        font { family: win.theme.font; pixelSize: 12 }
                    }
                }
                Repeater {
                    model: pr.nearby
                    SettingRow {
                        required property var modelData
                        label: modelData.name
                        hint: modelData.uri.startsWith("ipp://") || modelData.uri.startsWith("ipps://") || modelData.uri.startsWith("dnssd://")
                              ? (modelData.uri.indexOf("usb") >= 0 ? "USB" : "Network") : "USB"
                        PillButton { primary: true; text: "Add"; busy: pr.busy === modelData.uri
                                     onClicked: pr.act(["add", modelData.uri, modelData.name], modelData.uri) }
                    }
                }
                Row {
                    x: 16; spacing: 8; topPadding: 4; bottomPadding: 14
                    PillButton { text: pr.searching ? "Searching…" : "Search Again"; enabled: !pr.searching; onClicked: pr.search() }
                    PillButton { text: "Other Printer…"; onClicked: Quickshell.execDetached(["system-config-printer"]) }
                }
            }
            Text {
                width: parent.width; wrapMode: Text.Wrap
                text: "Modern printers (AirPrint / IPP Everywhere, network or USB) need no drivers. For older ones, “Other Printer…” lets you pick a driver."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    // ---- Power & Lock -----------------------------------------------------------
    Component {
        id: powerPage
        Column {
            id: pp
            spacing: 14
            readonly property var minutes: [1, 2, 5, 10, 15, 30, 60, 0].map(m => ({ value: m, label: m === 0 ? "Never" : m === 60 ? "1 hour" : m + (m === 1 ? " minute" : " minutes") }))
            PageTitle { text: "Power & Lock" }
            Card {
                heading: "WHEN INACTIVE"
                SettingRow {
                    label: "Lock the screen after"
                    UiDropdown { theme: win.theme; window: win; options: pp.minutes; value: win.settings.lockAfterMin; onPicked: v => win.settings.lockAfterMin = v }
                }
                SettingRow {
                    label: "Turn the display off after"
                    UiDropdown { theme: win.theme; window: win; options: pp.minutes; value: win.settings.displayOffAfterMin; onPicked: v => win.settings.displayOffAfterMin = v }
                }
                SettingRow {
                    visible: win.canSleep
                    label: "Sleep on battery after"
                    UiDropdown { theme: win.theme; window: win; options: pp.minutes; value: win.settings.suspendAfterMin; onPicked: v => win.settings.suspendAfterMin = v }
                }
            }
            Card {
                heading: "POWER MODE"
                Item {
                    width: parent.width; height: pms.implicitHeight + 16
                    PowerModeSelector { id: pms; x: 16; width: parent.width - 32; theme: win.theme }
                }
                SettingRow {
                    label: "Power Saver on low battery"
                    hint: "Below 20% on battery; back to your mode when you plug in."
                    UiSwitch { theme: win.theme; checked: win.settings.autoPowerSaver; onToggled: c => win.settings.autoPowerSaver = c }
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "The screen always locks before the computer sleeps. Apps playing video keep the display awake."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    // ---- Location & Weather -------------------------------------------------------
    Component {
        id: locationPage
        Column {
            id: lp
            spacing: 14
            property var results: []
            property string status: ""
            Process {
                id: geo
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const r = JSON.parse(text).results || [];
                            lp.results = r.map(x => ({ name: x.name, detail: [x.admin1, x.country].filter(v => v).join(", "),
                                                       lat: x.latitude, lon: x.longitude }));
                            lp.status = r.length ? "" : "No places found.";
                        } catch (e) { lp.status = "Search failed. Are you online?"; }
                    }
                }
            }
            function search(q) {
                if (!q.trim()) return;
                lp.status = "Searching…";
                geo.command = ["curl", "-fsS", "--max-time", "10", "-G", "https://geocoding-api.open-meteo.com/v1/search",
                               "--data-urlencode", "name=" + q.trim(), "-d", "count=6", "-d", "language=en"];
                geo.running = true;
            }
            function choose(name, lat, lon) {
                win.settings.locationName = name;
                win.settings.latitude = lat;
                win.settings.longitude = lon;
                lp.results = [];
                lp.status = "";
            }
            Process {
                id: ipgeo
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const d = JSON.parse(text);
                            if (d.latitude === undefined) throw 0;
                            lp.choose(d.city || d.region || "Current location", d.latitude, d.longitude);
                        } catch (e) { lp.status = "Couldn't detect your location."; }
                    }
                }
            }

            PageTitle { text: "Location & Weather" }
            Card {
                heading: "LOCATION"
                SettingRow {
                    label: win.settings.locationName || "Not set"
                    hint: win.settings.locationName
                        ? win.settings.latitude.toFixed(2) + ", " + win.settings.longitude.toFixed(2) + "  ·  used for weather, Night Light and the time-of-day wallpaper"
                        : "Used for weather, Night Light and the time-of-day wallpaper."
                    Row {
                        spacing: 8
                        Rectangle {
                            width: 150; height: 30; radius: 8
                            color: dh.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "Detect automatically"; color: win.theme.text; font { family: win.theme.font; pixelSize: 12 } }
                            HoverHandler { id: dh }
                            TapHandler {
                                onTapped: {
                                    lp.status = "Detecting…";
                                    ipgeo.command = ["curl", "-fsS", "--max-time", "10", "https://ipapi.co/json/"];
                                    ipgeo.running = true;
                                }
                            }
                        }
                        Rectangle {
                            visible: win.settings.locationName !== ""
                            width: 30; height: 30; radius: 8
                            color: ch.hovered ? Qt.rgba(1, 0.4, 0.4, 0.25) : Qt.rgba(1, 1, 1, 0.08)
                            Text { anchors.centerIn: parent; text: "close"; color: win.theme.text; font { family: win.theme.iconFont; pixelSize: 16 } }
                            HoverHandler { id: ch }
                            TapHandler { onTapped: win.settings.locationName = "" }
                        }
                    }
                }
                Item {
                    width: parent.width; height: 46
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; margins: 16; verticalCenter: parent.verticalCenter }
                        height: 34; radius: 8
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Text {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            visible: city.text === ""
                            text: "Search for a city…"
                            color: win.theme.textDim
                            font: city.font
                        }
                        TextInput {
                            id: city
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            verticalAlignment: TextInput.AlignVCenter
                            color: win.theme.text
                            font { family: win.theme.font; pixelSize: 13 }
                            onAccepted: lp.search(text)
                        }
                    }
                }
                Repeater {
                    model: lp.results
                    Rectangle {
                        required property var modelData
                        x: 16; width: parent.width - 32; height: 38; radius: 8
                        color: rh2.hovered ? Qt.rgba(1, 1, 1, 0.10) : "transparent"
                        Text {
                            anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                            text: modelData.name + "  <font color='#99a0bd'>" + modelData.detail + "</font>"
                            textFormat: Text.StyledText
                            color: win.theme.text
                            font { family: win.theme.font; pixelSize: 13 }
                        }
                        HoverHandler { id: rh2; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: lp.choose(modelData.name, modelData.lat, modelData.lon) }
                    }
                }
                Text {
                    visible: lp.status !== ""
                    x: 16; bottomPadding: 12
                    text: lp.status
                    color: win.theme.textDim
                    font { family: win.theme.font; pixelSize: 12 }
                }
                Item { width: 1; height: 6 }
            }
            Card {
                heading: "WEATHER"
                SettingRow {
                    label: "Temperature"
                    UiSegmented {
                        theme: win.theme
                        value: win.settings.temperatureUnit
                        options: [{ value: "celsius", label: "°C" }, { value: "fahrenheit", label: "°F" }]
                        onPicked: v => win.settings.temperatureUnit = v
                    }
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Forecasts by Open-Meteo (no account needed). “Detect automatically” asks ipapi.co for an approximate location based on your network address."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    // ---- Default Apps ---------------------------------------------------------------
    Component {
        id: defaultAppsPage
        Column {
            id: da
            spacing: 14
            property var cats: []
            readonly property string helper: Quickshell.shellDir + "/scripts/default-apps.py"
            function refresh() { if (!daList.running) daList.running = true; }
            Component.onCompleted: refresh()
            Process {
                id: daList
                command: ["python3", "-I", da.helper, "list"]
                stdout: StdioCollector { onStreamFinished: { try { da.cats = JSON.parse(text); } catch (e) {} } }
            }
            Process { id: daSet; onExited: da.refresh() }

            PageTitle { text: "Default Apps" }
            Card {
                Repeater {
                    model: da.cats
                    Item {
                        id: daRow
                        required property var modelData
                        readonly property var c: modelData
                        width: parent.width; height: 56
                        Rectangle {
                            id: daIcon
                            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                            width: 32; height: 32; radius: 9
                            color: Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.16)
                            Text { anchors.centerIn: parent; text: daRow.c.icon; color: win.theme.accent; font { family: win.theme.iconFont; pixelSize: 18 } }
                        }
                        Text {
                            anchors { left: daIcon.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                            text: daRow.c.label; color: win.theme.text
                            font { family: win.theme.font; pixelSize: 13 }
                        }
                        UiDropdown {
                            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                            visible: daRow.c.apps.length > 0
                            theme: win.theme; window: win
                            value: daRow.c.current
                            options: daRow.c.apps.map(a => ({ value: a.id, label: a.name }))
                            onPicked: v => { daSet.command = ["python3", "-I", da.helper, "set", daRow.c.key, v]; daSet.running = true; }
                        }
                        PillButton {
                            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                            visible: daRow.c.apps.length === 0
                            text: daRow.c.key === "mail" ? "Get an Email App…" : "Find an App…"
                            onClicked: Quickshell.execDetached(["quickshell", "ipc", "-p", Quickshell.shellDir + "/shell.qml", "call", "apps", "openPage",
                                                                daRow.c.key === "mail" ? "communication" : "discover"])
                        }
                    }
                }
            }
            Text {
                width: parent.width; wrapMode: Text.Wrap
                text: "Each choice covers every file type of its kind (for Images: JPEG, PNG, WebP, …). Apps you install from the App Store show up here."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    // ---- Plugins ------------------------------------------------------------------
    Component {
        id: pluginsPage
        Column {
            spacing: 14
            Component.onCompleted: if (win.plugins) win.plugins.rescan()
            PageTitle { text: "Plugins" }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Plugins add widgets to the top bar and sections to the control center."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 13 }
            }
            Card {
                Repeater {
                    model: win.plugins ? win.plugins.plugins : []
                    SettingRow {
                        required property var modelData
                        label: modelData.name + (modelData.version ? "  " + modelData.version : "")
                        hint: modelData.description + "\n" + [modelData.builtin ? "Built in" : "Installed by you",
                              modelData.bar ? "top bar" : "", modelData.controlCenter ? "control center" : ""]
                              .filter(x => x).join(" · ")
                        UiSwitch {
                            theme: win.theme
                            checked: win.plugins.isEnabled(modelData.id)
                            onToggled: c => win.plugins.setEnabled(modelData.id, c)
                        }
                    }
                }
                Text {
                    visible: !win.plugins || win.plugins.plugins.length === 0
                    x: 16; topPadding: 8; bottomPadding: 16
                    text: "No plugins found."
                    color: win.theme.textDim
                    font { family: win.theme.font; pixelSize: 13 }
                }
            }
            Row {
                spacing: 8
                Repeater {
                    model: [
                        { label: "Open Plugins Folder", run: () => win.plugins.openUserDir() },
                        { label: "Reload", run: () => win.plugins.rescan() },
                        { label: "How to Write a Plugin", run: () => Quickshell.execDetached(["gnome-text-editor", Quickshell.shellDir + "/plugins/README.md"]) },
                    ]
                    Rectangle {
                        required property var modelData
                        width: pl.implicitWidth + 26; height: 32; radius: 8
                        color: ph2.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08)
                        Text { id: pl; anchors.centerIn: parent; text: modelData.label; color: win.theme.text; font { family: win.theme.font; pixelSize: 12 } }
                        HoverHandler { id: ph2 }
                        TapHandler { onTapped: modelData.run() }
                    }
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Your own plugins go in ~/.local/share/myshell/plugins/<name>/ — a manifest.json plus Bar.qml and/or ControlCenter.qml."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    // ---- Backups (Déjà Dup) ------------------------------------------------------
    Component {
        id: backupsPage
        Column {
            id: bk
            spacing: 14
            property var st: ({})
            function refresh() { reader.running = true; }
            Component.onCompleted: refresh()
            Process {
                id: reader
                command: ["sh", "-c", "for k in last-backup periodic periodic-period backend; do printf '%s=%s\\n' $k \"$(gsettings get org.gnome.DejaDup $k)\"; done; " +
                                      "printf 'local=%s\\n' \"$(gsettings get org.gnome.DejaDup.Local folder)\"; " +
                                      "printf 'drive=%s\\n' \"$(gsettings get org.gnome.DejaDup.Drive name 2>/dev/null)\""]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const o = {};
                        for (const l of text.split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1).replace(/^'|'$/g, ""); }
                        bk.st = o;
                    }
                }
            }
            function set(key, value) {
                Quickshell.execDetached(["gsettings", "set", "org.gnome.DejaDup", key, value]);
                refreshLater.restart();
            }
            Timer { id: refreshLater; interval: 400; onTriggered: bk.refresh() }
            // Re-read after Déjà Dup windows close etc.
            Timer { interval: 5000; running: true; repeat: true; onTriggered: bk.refresh() }

            readonly property bool configured: !!st.backend && st.backend !== "auto"
            readonly property string lastText: {
                if (!st["last-backup"]) return configured ? "Not backed up yet" : "Backups aren't set up yet";
                const d = new Date(st["last-backup"]), mins = Math.round((Date.now() - d) / 60000);
                const ago = mins < 2 ? "just now" : mins < 60 ? mins + " minutes ago" : mins < 1440 ? Math.round(mins / 60) + " hours ago"
                          : Math.round(mins / 1440) + " days ago";
                return "Last backup " + ago;
            }
            readonly property string destination: ({ "drive": "External drive" + (st.drive ? " · " + st.drive : ""),
                                                     "local": "Folder · " + (st.local || ""), "remote": "Network server",
                                                     "google": "Google Drive", "microsoft": "OneDrive" })[st.backend] || ""
            function run(args) { Quickshell.execDetached(["deja-dup"].concat(args)); }

            PageTitle { text: "Backups" }
            Card {
                Item {
                    width: parent.width; height: 84
                    Rectangle {
                        id: bkIcon
                        anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                        width: 48; height: 48; radius: 14
                        color: bk.configured && bk.st["last-backup"] ? Qt.rgba(0.56, 0.84, 0.63, 0.18) : Qt.rgba(0.94, 0.81, 0.54, 0.18)
                        Text {
                            anchors.centerIn: parent
                            text: bk.configured && bk.st["last-backup"] ? "cloud_done" : "cloud_off"
                            color: bk.configured && bk.st["last-backup"] ? "#8fd6a0" : "#f0cf8a"
                            font { family: win.theme.iconFont; pixelSize: 26 }
                        }
                    }
                    Column {
                        anchors { left: bkIcon.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        Text { text: bk.lastText; color: win.theme.text; font { family: win.theme.font; pixelSize: 15; weight: Font.DemiBold } }
                        Text {
                            text: bk.configured ? bk.destination : "Choose where to keep copies of your files: an external drive, a folder, or a network server."
                            color: win.theme.textDim
                            font { family: win.theme.font; pixelSize: 12 }
                        }
                    }
                }
                Row {
                    x: 16; spacing: 8; bottomPadding: 16
                    Repeater {
                        model: bk.configured
                            ? [{ label: "Back Up Now", primary: true, run: () => bk.run(["--backup"]) },
                               { label: "Restore Files…", run: () => bk.run([]) },
                               { label: "Backup Settings…", run: () => bk.run([]) }]
                            : [{ label: "Set Up Backups…", primary: true, run: () => bk.run([]) }]
                        Rectangle {
                            required property var modelData
                            width: bl.implicitWidth + 28; height: 32; radius: 8
                            color: modelData.primary ? win.theme.accent : (bh2.hovered ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.08))
                            Text { id: bl; anchors.centerIn: parent; text: modelData.label; color: modelData.primary ? "#0b0e1c" : win.theme.text
                                   font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold } }
                            HoverHandler { id: bh2 }
                            TapHandler { onTapped: modelData.run() }
                        }
                    }
                }
            }
            Card {
                heading: "SCHEDULE"
                visible: bk.configured
                SettingRow {
                    label: "Back up automatically"
                    hint: "In the background, when the computer is idle and the destination is available."
                    UiSwitch { theme: win.theme; checked: bk.st.periodic === "true"; onToggled: c => bk.set("periodic", c ? "true" : "false") }
                }
                SettingRow {
                    label: "How often"
                    UiSegmented {
                        theme: win.theme
                        value: bk.st["periodic-period"] || "7"
                        options: [{ value: "1", label: "Daily" }, { value: "7", label: "Weekly" }]
                        onPicked: v => bk.set("periodic-period", v)
                    }
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Your home folder is backed up, except Trash, Downloads and caches. Backups are encrypted if you choose a password, and old ones are thinned out automatically. Powered by Déjà Dup and restic."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    // ---- Users ------------------------------------------------------------------
    Component {
        id: usersPage
        Column {
            id: up
            spacing: 14
            readonly property string user: Quickshell.env("USER")
            Accounts { id: accounts }
            readonly property string realName: { const a = accounts.find(user); return a ? a.realName : user; }
            property string uid: ""
            property string current: "/var/lib/AccountsService/icons/" + user
            property int rev: 0
            property var pictures: []
            property string status: ""

            Process {
                running: true
                command: ["id", "-u"]
                stdout: StdioCollector { onStreamFinished: up.uid = text.trim() }
            }
            Process {
                running: true
                command: ["sh", "-c", "find /usr/share/myshell/avatars \"$HOME/Pictures\" -maxdepth 2 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) 2>/dev/null | head -60"]
                stdout: StdioCollector { onStreamFinished: up.pictures = text.split("\n").filter(l => l) }
            }
            Process {
                id: setIcon
                onExited: code => { up.status = code === 0 ? "" : "Couldn't change the picture."; up.rev++; }
            }
            function choose(path) {
                setIcon.command = ["gdbus", "call", "--system", "--dest", "org.freedesktop.Accounts",
                    "--object-path", "/org/freedesktop/Accounts/User" + uid,
                    "--method", "org.freedesktop.Accounts.User.SetIconFile", path];
                setIcon.running = true;
            }

            PageTitle { text: "Users" }
            Card {
                Row {
                    x: 16; spacing: 16; topPadding: 8; bottomPadding: 16
                    Item {
                        width: 72; height: 72
                        Avatar {
                            id: big
                            anchors.fill: parent
                            size: 72
                            userName: up.user
                            realName: up.realName
                            revision: up.rev
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text { text: up.realName; color: win.theme.text; font { family: win.theme.font; pixelSize: 16; weight: Font.DemiBold } }
                        Text { text: up.user; color: win.theme.textDim; font { family: win.theme.font; pixelSize: 12 } }
                        Text { text: up.status || "Shown on the lock screen and login screen."; color: up.status ? "#ffb3b3" : win.theme.textDim; font { family: win.theme.font; pixelSize: 12 } }
                    }
                }
            }
            Card {
                heading: "CHOOSE A PICTURE"
                Flow {
                    x: 16; width: parent.width - 32; spacing: 12; bottomPadding: 16
                    Repeater {
                        model: up.pictures
                        Item {
                            required property string modelData
                            width: 64; height: 64
                            ClippingRectangle {
                                anchors.fill: parent
                                radius: 32
                                Image {
                                    anchors.fill: parent
                                    source: "file://" + modelData
                                    sourceSize: Qt.size(128, 128)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                }
                            }
                            Rectangle {
                                anchors.fill: parent; radius: 32; color: "transparent"
                                border.color: ah.hovered ? win.theme.accent : "transparent"; border.width: 2
                            }
                            HoverHandler { id: ah; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: up.choose(modelData) }
                        }
                    }
                }
            }
            Text {
                width: parent.width
                wrapMode: Text.Wrap
                text: "Pictures come from the built-in set and your Pictures folder."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    // ---- About ---------------------------------------------------------------
    Component {
        id: aboutPage
        Column {
            id: ab
            spacing: 14
            property var info: ({})
            Process {
                running: true
                command: ["sh", "-c",
                    ". /etc/os-release; echo \"os=$PRETTY_NAME\"; echo \"host=$(hostname)\"; echo \"kernel=$(uname -r)\"; " +
                    "echo \"cpu=$(lscpu | sed -n 's/^Model name: *//p' | head -1) ($(nproc) cores)\"; " +
                    "echo \"mem=$(free -h | awk '/^Mem:/{print $2}')\"; " +
                    "echo \"gpu=$(eglinfo -B 2>/dev/null | sed -n 's/^OpenGL core profile renderer: //p;s/^OpenGL compatibility profile renderer: //p' | head -1)\"; " +
                    "echo \"disk=$(df -h / | awk 'NR==2{print $3\" of \"$2\" used\"}')\"; " +
                    "echo \"niri=$(niri --version | cut -d' ' -f2)\"; echo \"qs=$(quickshell --version | cut -d' ' -f2)\""]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const o = {};
                        for (const l of text.split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1); }
                        ab.info = o;
                    }
                }
            }
            PageTitle { text: "About" }
            Card {
                Repeater {
                    model: [["Name", "host"], ["System", "os"], ["Kernel", "kernel"], ["Processor", "cpu"], ["Memory", "mem"],
                            ["Graphics", "gpu"], ["Disk", "disk"], ["Compositor", "niri"], ["Shell", "qs"]]
                    SettingRow {
                        required property var modelData
                        label: modelData[0]
                        Text {
                            text: modelData[1] === "niri" ? "niri " + (ab.info.niri || "")
                                : modelData[1] === "qs" ? "Quickshell " + (ab.info.qs || "")
                                : (ab.info[modelData[1]] || "—")
                            color: win.theme.textDim
                            font { family: win.theme.font; pixelSize: 13 }
                        }
                    }
                }
            }
            Card {
                SettingRow {
                    label: "Welcome tour"
                    hint: "Network, location, look, picture and backups, step by step."
                    PillButton { text: "Run Setup Again"; onClicked: win.settings.setupDone = false }
                }
            }
        }
    }
}
