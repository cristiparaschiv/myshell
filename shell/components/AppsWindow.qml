import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// "Apps": curated store for Flathub (per-user) and Debian (PackageKit) apps.
// All package work goes through scripts/myshell-apps.py, which streams JSON
// progress lines; jobs run one at a time from a queue.
FloatingWindow {
    id: win

    property var theme
    property string page: "discover"          // discover | <category id> | installed | search
    property string query: ""

    readonly property string helper: Quickshell.shellDir + "/scripts/myshell-apps.py"
    readonly property string catalogPath: Quickshell.shellDir + "/data/catalog.json"

    function show(pageName) {
        if (pageName) page = pageName;
        visible = false;
        visible = true;
        refreshState();
        if (page === "installed") { refreshInstalled(); refreshUpdates(); }
        if (page === "essentials") refreshEssentials();
    }

    title: "Apps"
    visible: false
    implicitWidth: 1000
    implicitHeight: 680
    minimumSize: Qt.size(820, 520)
    color: "#151827"

    // ---- catalog + state ------------------------------------------------------
    property var catalog: ({ categories: [], apps: [], featured: [] })
    FileView {
        path: win.catalogPath
        onLoaded: win.catalog = JSON.parse(text())
    }
    property var state: ({})                  // id -> { installed, available, icon, scope }
    property bool online: true
    property var installedApps: []            // flatpak apps not necessarily in the catalog
    property var updates: ({ flatpak: 0, system: 0, firmware: 0 })

    function app(id) { return catalog.apps.find(a => a.id === id); }
    function iconFor(a) {
        const s = state[a.id];
        if (s && s.icon) return "file://" + s.icon;
        return Quickshell.iconPath(a.icon || a.id, "application-x-executable");
    }
    function appsIn(cat) { return catalog.apps.filter(a => a.category === cat); }
    readonly property var searchResults: {
        const q = query.trim().toLowerCase();
        if (!q) return [];
        return catalog.apps.filter(a => (a.name + " " + a.summary + " " + a.id).toLowerCase().includes(q));
    }

    // One-shot JSON command runner.
    component Query: Process {
        id: q
        signal result(var o)
        stdout: SplitParser {
            onRead: line => { let o; try { o = JSON.parse(line); } catch (e) { return; } q.result(o); }
        }
    }
    Query {
        id: stateQuery
        command: ["python3", "-I", win.helper, "state", win.catalogPath]
        onResult: o => { if (o.event === "state") { win.state = o.apps; win.online = o.online; } }
    }
    Query {
        id: installedQuery
        command: ["python3", "-I", win.helper, "installed"]
        onResult: o => { if (o.event === "installed") win.installedApps = o.apps; }
    }
    Query {
        id: updatesQuery
        command: ["python3", "-I", win.helper, "updates"]
        onResult: o => { if (o.event === "updates") win.updates = o; }
    }
    Query {
        id: refreshQuery
        command: ["python3", "-I", win.helper, "refresh"]
        onExited: win.refreshState()
    }
    // Essentials: detected hardware and bundles.
    property var hardware: []
    property var bundleState: ({})
    property bool nonfree: false
    property bool scanning: false
    Query {
        id: hardwareQuery
        command: ["python3", "-I", win.helper, "hardware"]
        onResult: o => { if (o.event === "hardware") { win.hardware = o.items; win.nonfree = o.nonfree; } }
        onExited: win.scanning = false
    }
    Query {
        id: bundleQuery
        command: ["python3", "-I", win.helper, "bundle-state", win.catalogPath]
        onResult: o => { if (o.event === "bundles") { win.bundleState = o.bundles; win.nonfree = o.nonfree; } }
    }
    function refreshEssentials() {
        if (!hardwareQuery.running) { win.scanning = true; hardwareQuery.running = true; }
        if (!bundleQuery.running) bundleQuery.running = true;
    }

    function refreshState() { if (!stateQuery.running) stateQuery.running = true; }
    function refreshInstalled() { if (!installedQuery.running) installedQuery.running = true; }
    function refreshUpdates() { if (!updatesQuery.running) updatesQuery.running = true; }

    // First open: fetch fresh Flathub metadata (icons, availability).
    property bool refreshedOnce: false
    onVisibleChanged: if (visible && !refreshedOnce) { refreshedOnce = true; refreshQuery.running = true; }

    // ---- job queue -----------------------------------------------------------
    property var queue: []                    // [{ op, source, id, name }]
    property var current: null
    property real progress: 0
    property string progressStatus: ""
    property var errors: ({})                 // id -> message

    function enqueue(op, a) {
        if (busy(a.id)) return;
        const e = Object.assign({}, errors); delete e[a.id]; errors = e;
        queue = queue.concat([Object.assign({}, a, { op })]);
        next();
    }
    function busy(id) { return (current && current.id === id) || queue.some(j => j.id === id); }
    function next() {
        if (current || queue.length === 0) return;
        current = queue[0];
        queue = queue.slice(1);
        progress = 0;
        progressStatus = current.op === "update" ? "Preparing updates" : "Starting";
        job.command = current.op === "update" ? ["python3", "-I", helper, "update"]
            : current.op === "bundle" ? ["python3", "-I", helper, "install-bundle", catalogPath, current.bundle]
            : current.op === "packages" ? ["python3", "-I", helper, "install-packages"].concat(current.packages)
            : ["python3", "-I", helper, current.op, current.source, current.id];
        job.running = true;
    }
    Process {
        id: job
        stdout: SplitParser {
            onRead: line => {
                let o; try { o = JSON.parse(line); } catch (e) { return; }
                if (o.event === "progress") { win.progress = o.percent / 100; win.progressStatus = o.status || ""; }
                else if (o.event === "status") win.progressStatus = o.status;
                else if (o.event === "error" && win.current) {
                    const e = Object.assign({}, win.errors); e[win.current.id] = o.message; win.errors = e;
                }
            }
        }
        onExited: code => {
            const done = win.current;
            win.current = null;
            win.refreshState();
            win.refreshInstalled();
            if (done && done.op === "update") win.refreshUpdates();
            if (done && (done.op === "bundle" || done.op === "packages")) win.refreshEssentials();
            if (done && code === 0 && (done.op === "bundle" || done.op === "packages")) {
                // Say what was skipped (e.g. Steam has no ARM build), not just "installed".
                const st = done.op === "bundle" ? win.bundleState[done.bundle] : null;
                const skipped = st ? st.unavailable.map(id => (win.app(id) || { name: id }).name) : [];
                Quickshell.execDetached(["notify-send", "-a", "Apps", "-i", "system-software-install", done.name + " installed",
                    skipped.length ? "Skipped (not available on this device): " + skipped.join(", ") + "."
                    : done.op === "packages" && done.restart ? "Restart to start using it." : "Ready to use."]);
            }
            if (done && code === 0 && done.op === "install")
                Quickshell.execDetached(["notify-send", "-a", "Apps", "-i", "system-software-install", done.name + " installed",
                                         "Find it in the launcher."]);
            win.next();
        }
    }

    function open(a) {
        if (a.source === "flathub") Quickshell.execDetached(["flatpak", "run", a.id]);
        else if (a.desktop) { const e = DesktopEntries.byId(a.desktop); if (e) e.execute(); }
        else if (a.command) Quickshell.execDetached(["foot", "sh", "-c", a.command]);
        win.visible = false;
    }

    // ---- pieces ------------------------------------------------------------------
    component ActionButton: Rectangle {
        id: btn
        property string text: ""
        property bool primary: false
        signal clicked()
        width: Math.max(84, t.implicitWidth + 26); height: 30; radius: 15
        color: primary ? win.theme.accent : (bh.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
        opacity: primary && bh.hovered ? 0.88 : 1
        Text {
            id: t
            anchors.centerIn: parent
            text: btn.text
            color: btn.primary ? "#0b0e1c" : win.theme.text
            font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold }
        }
        HoverHandler { id: bh; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: btn.clicked() }
    }

    // Install / progress / open+remove / unavailable, for one app.
    component AppControl: Item {
        id: ctl
        required property var app
        // Apps listed on the Installed page may not be in the catalog state.
        readonly property var st: win.state[app.id] || (app.installedHint ? { installed: true, available: true } : null)
        readonly property bool isCurrent: !!(win.current && win.current.id === app.id)
        readonly property bool queued: win.queue.some(j => j.id === app.id)
        // Size by the visible state only (hidden states would widen it).
        width: isCurrent ? 120 : queued ? waiting.implicitWidth : buttons.implicitWidth
        height: 30

        Row {
            id: buttons
            spacing: 6
            visible: !ctl.isCurrent && !ctl.queued
            ActionButton {
                visible: !!ctl.st && !ctl.st.installed && ctl.st.available
                text: "Install"; primary: true
                onClicked: win.enqueue("install", ctl.app)
            }
            ActionButton {
                visible: !!ctl.st && ctl.st.installed && !!(ctl.app.source === "flathub" || ctl.app.desktop || ctl.app.command)
                text: "Open"
                onClicked: win.open(ctl.app)
            }
            Rectangle {
                visible: !!ctl.st && ctl.st.installed
                width: 30; height: 30; radius: 15
                color: rh.hovered ? Qt.rgba(1, 0.4, 0.4, 0.25) : Qt.rgba(1, 1, 1, 0.08)
                Text { anchors.centerIn: parent; text: "delete"; color: win.theme.text; font { family: win.theme.iconFont; pixelSize: 16 } }
                HoverHandler { id: rh; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: win.enqueue("remove", ctl.app) }
            }
            Text {
                visible: !!ctl.st && !ctl.st.available && !ctl.st.installed
                anchors.verticalCenter: parent.verticalCenter
                text: win.online ? "Not available for this device" : "Offline"
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 11 }
            }
        }
        // Queued
        Text {
            id: waiting
            visible: ctl.queued
            anchors.verticalCenter: parent.verticalCenter
            text: "Waiting…"
            color: win.theme.textDim
            font { family: win.theme.font; pixelSize: 12 }
        }
        // In progress
        Column {
            visible: ctl.isCurrent
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Rectangle {
                width: 120; height: 6; radius: 3
                color: Qt.rgba(1, 1, 1, 0.14)
                Rectangle {
                    width: parent.width * win.progress; height: parent.height; radius: 3
                    color: win.theme.accent
                    Behavior on width { NumberAnimation { duration: 200 } }
                }
            }
            Text {
                text: (win.current && win.current.op === "remove" ? "Removing" : win.progressStatus || "Installing")
                      + "  " + Math.round(win.progress * 100) + "%"
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 10 }
            }
        }
    }

    component AppCard: Rectangle {
        id: card
        required property var app
        width: 300; height: 96
        radius: 14
        color: ch.hovered ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.05)
        HoverHandler { id: ch }

        IconImage {
            id: ic
            anchors { left: parent.left; leftMargin: 14; top: parent.top; topMargin: 14 }
            implicitSize: 48
            source: win.iconFor(card.app)
            mipmap: true
        }
        Column {
            anchors { left: ic.right; leftMargin: 12; right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12 }
            spacing: 2
            Row {
                spacing: 6
                Text {
                    text: card.app.name
                    color: win.theme.text
                    font { family: win.theme.font; pixelSize: 14; weight: Font.DemiBold }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: srcLabel.implicitWidth + 10; height: 16; radius: 4
                    color: Qt.rgba(1, 1, 1, 0.08)
                    Text {
                        id: srcLabel
                        anchors.centerIn: parent
                        text: card.app.source === "flathub" ? "Flathub" : "Debian"
                        color: win.theme.textDim
                        font { family: win.theme.font; pixelSize: 9; weight: Font.DemiBold }
                    }
                }
            }
            Text {
                width: parent.width
                text: card.app.summary
                wrapMode: Text.Wrap
                maximumLineCount: 1
                elide: Text.ElideRight
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
        AppControl {
            app: card.app
            anchors { left: ic.right; leftMargin: 12; bottom: parent.bottom; bottomMargin: 10 }
        }
        Text {
            visible: !!win.errors[card.app.id]
            anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 16 }
            width: 120
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideRight
            text: win.errors[card.app.id] || ""
            color: "#ffb3b3"
            font { family: win.theme.font; pixelSize: 10 }
        }
    }

    component SectionTitle: Item {
        property string text: ""
        property string action: ""
        signal actionClicked()
        width: parent ? parent.width : 0
        height: 32
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: parent.text
            color: win.theme.text
            font { family: win.theme.font; pixelSize: 17; weight: Font.DemiBold }
        }
        Text {
            visible: parent.action !== ""
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            text: parent.action
            color: ah.hovered ? win.theme.text : win.theme.accent
            font { family: win.theme.font; pixelSize: 12; weight: Font.Medium }
            HoverHandler { id: ah; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: parent.parent.actionClicked() }
        }
    }

    // ---- sidebar -------------------------------------------------------------------
    Rectangle {
        id: sidebar
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 220
        color: "#101320"

        Column {
            anchors { fill: parent; margins: 12; topMargin: 16 }
            spacing: 2

            Rectangle {
                width: parent.width; height: 34; radius: 9
                color: Qt.rgba(1, 1, 1, 0.08)
                Text {
                    id: sIcon
                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    text: "search"; color: win.theme.textDim
                    font { family: win.theme.iconFont; pixelSize: 17 }
                }
                Text {
                    anchors { left: searchInput.left; verticalCenter: parent.verticalCenter }
                    visible: searchInput.text === ""
                    text: "Search"
                    color: win.theme.textDim
                    font: searchInput.font
                }
                TextInput {
                    id: searchInput
                    anchors { left: sIcon.right; leftMargin: 8; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    color: win.theme.text
                    font { family: win.theme.font; pixelSize: 13 }
                    onTextChanged: { win.query = text; if (text) win.page = "search"; else if (win.page === "search") win.page = "discover"; }
                }
            }
            Item { width: 1; height: 10 }

            Repeater {
                model: [{ id: "discover", name: "Discover", icon: "auto_awesome" },
                        { id: "essentials", name: "Essentials", icon: "verified_user" }]
                    .concat(win.catalog.categories)
                    .concat([{ id: "installed", name: "Installed", icon: "download_done" }])
                Rectangle {
                    required property var modelData
                    width: parent.width; height: 34; radius: 8
                    color: win.page === modelData.id ? Qt.rgba(1, 1, 1, 0.12) : (nh.hovered ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                    Row {
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        spacing: 10
                        Text {
                            text: modelData.icon
                            color: win.page === modelData.id ? win.theme.accent : win.theme.textDim
                            font { family: win.theme.iconFont; pixelSize: 18 }
                        }
                        Text {
                            text: modelData.name
                            color: win.theme.text
                            font { family: win.theme.font; pixelSize: 13; weight: win.page === modelData.id ? Font.DemiBold : Font.Normal }
                        }
                    }
                    // Update badge on "Installed".
                    Rectangle {
                        readonly property int n: win.updates.flatpak + win.updates.system + (win.updates.firmware || 0)
                        visible: modelData.id === "installed" && n > 0
                        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        width: Math.max(20, badge.implicitWidth + 10); height: 20; radius: 10
                        color: win.theme.accent
                        Text { id: badge; anchors.centerIn: parent; text: parent.n; color: "#0b0e1c"; font { family: win.theme.font; pixelSize: 11; weight: Font.Bold } }
                    }
                    HoverHandler { id: nh }
                    TapHandler {
                        onTapped: {
                            searchInput.text = "";
                            win.page = modelData.id;
                            if (modelData.id === "installed") { win.refreshInstalled(); win.refreshUpdates(); }
                            if (modelData.id === "essentials") win.refreshEssentials();
                        }
                    }
                }
            }
        }

        // Activity line at the bottom of the sidebar.
        Text {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
            visible: !!win.current
            elide: Text.ElideRight
            text: win.current ? (win.current.op === "update" ? "Updating…" : (win.current.op === "install" ? "Installing " : "Removing ") + win.current.name)
                                + (win.queue.length ? "  (+" + win.queue.length + " waiting)" : "") : ""
            color: win.theme.textDim
            font { family: win.theme.font; pixelSize: 11 }
        }
    }

    // ---- pages ---------------------------------------------------------------------
    Flickable {
        id: scroller
        anchors { left: sidebar.right; right: parent.right; top: parent.top; bottom: parent.bottom }
        contentHeight: pageLoader.height + 56
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Loader {
            id: pageLoader
            x: 26; y: 22
            width: parent.width - 52
            sourceComponent: win.page === "discover" ? discoverPage
                           : win.page === "essentials" ? essentialsPage
                           : win.page === "installed" ? installedPage
                           : win.page === "search" ? searchPage
                           : categoryPage
        }
        onContentHeightChanged: if (contentY > contentHeight - height) contentY = Math.max(0, contentHeight - height)
    }
    onPageChanged: scroller.contentY = 0

    readonly property int columns: Math.max(1, Math.floor((width - 220 - 52 + 14) / 314))


    // Install button / progress / installed state for an Essentials job.
    component JobButton: Item {
        id: jb
        required property string jobId
        property bool done: false
        property string doneText: "Installed"
        property bool enabledButton: true
        signal start()
        readonly property bool isCurrent: !!(win.current && win.current.id === jobId)
        readonly property bool queued: win.queue.some(j => j.id === jobId)
        width: isCurrent ? 140 : queued ? 70 : done ? doneLabel.implicitWidth : 84
        height: 30
        ActionButton {
            visible: !jb.done && !jb.isCurrent && !jb.queued
            text: "Install"; primary: true
            opacity: jb.enabledButton ? 1 : 0.4
            onClicked: if (jb.enabledButton) jb.start()
        }
        Text {
            id: doneLabel
            visible: jb.done && !jb.isCurrent
            anchors.verticalCenter: parent.verticalCenter
            text: "✓  " + jb.doneText
            color: "#8fd6a0"
            font { family: win.theme.font; pixelSize: 12; weight: Font.Medium }
        }
        Text {
            visible: jb.queued
            anchors.verticalCenter: parent.verticalCenter
            text: "Waiting…"; color: win.theme.textDim
            font { family: win.theme.font; pixelSize: 12 }
        }
        Column {
            visible: jb.isCurrent
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Rectangle {
                width: 140; height: 6; radius: 3
                color: Qt.rgba(1, 1, 1, 0.14)
                Rectangle {
                    width: parent.width * win.progress; height: parent.height; radius: 3
                    color: win.theme.accent
                    Behavior on width { NumberAnimation { duration: 200 } }
                }
            }
            Text {
                width: 140; elide: Text.ElideRight
                text: (win.progressStatus || "Installing") + "  " + Math.round(win.progress * 100) + "%"
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 10 }
            }
        }
    }

    Component {
        id: essentialsPage
        Column {
            spacing: 16
            Text {
                text: "Essentials"
                color: win.theme.text
                font { family: win.theme.font; pixelSize: 26; weight: Font.Bold }
            }
            Text {
                width: pageLoader.width
                wrapMode: Text.Wrap
                text: "Drivers for your hardware and popular add-ons, one click each."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 13 }
            }

            // ---- drivers ----
            SectionTitle {
                text: "Drivers"
                action: win.scanning ? "Scanning…" : "Scan again"
                onActionClicked: win.refreshEssentials()
            }
            Repeater {
                model: win.hardware
                Rectangle {
                    id: hw
                    required property var modelData
                    readonly property string jobId: "drivers:" + modelData.title
                    width: pageLoader.width
                    height: 74
                    radius: 14
                    color: Qt.rgba(1, 1, 1, 0.05)
                    Rectangle {
                        id: hwIcon
                        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                        width: 42; height: 42; radius: 12
                        color: Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.18)
                        Text {
                            anchors.centerIn: parent
                            text: ({ gpu: "developer_board", wifi: "wifi", cpu: "memory", firmware: "extension", device: "devices_other" })[hw.modelData.kind] || "settings"
                            color: win.theme.accent
                            font { family: win.theme.iconFont; pixelSize: 22 }
                        }
                    }
                    Column {
                        anchors { left: hwIcon.right; leftMargin: 14; right: hwButton.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        Row {
                            spacing: 8
                            Text { text: hw.modelData.title; color: win.theme.text; font { family: win.theme.font; pixelSize: 14; weight: Font.DemiBold } }
                            Rectangle {
                                visible: hw.modelData.nonfree && !hw.modelData.installed && hw.modelData.packages.length > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: nfl.implicitWidth + 10; height: 16; radius: 4
                                color: Qt.rgba(1, 0.8, 0.5, 0.15)
                                Text { id: nfl; anchors.centerIn: parent; text: "Non-free"; color: "#f0cf8a"; font { family: win.theme.font; pixelSize: 9; weight: Font.DemiBold } }
                            }
                        }
                        Text { width: parent.width; elide: Text.ElideRight; text: hw.modelData.detail; color: win.theme.textDim; font { family: win.theme.font; pixelSize: 12 } }
                        Text { width: parent.width; elide: Text.ElideRight; text: hw.modelData.note; color: Qt.rgba(1, 1, 1, 0.45); font { family: win.theme.font; pixelSize: 11 } }
                    }
                    JobButton {
                        id: hwButton
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        jobId: hw.jobId
                        done: hw.modelData.installed
                        doneText: hw.modelData.packages.length ? "Installed" : "Nothing needed"
                        onStart: win.enqueue("packages", { id: hw.jobId, name: hw.modelData.title + " drivers",
                                                           packages: hw.modelData.packages, restart: hw.modelData.kind === "gpu" })
                    }
                }
            }
            Text {
                visible: win.hardware.length === 0 && !win.scanning
                text: "Nothing to show yet. Click “Scan again”."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 13 }
            }

            // ---- bundles ----
            SectionTitle { text: "Add-ons" }
            Grid {
                columns: Math.max(1, Math.min(3, win.columns))
                spacing: 14
                Repeater {
                    model: win.catalog.bundles || []
                    Rectangle {
                        id: bc
                        required property var modelData
                        readonly property var st: win.bundleState[modelData.id] || null
                        readonly property int cols: Math.max(1, Math.min(3, win.columns))
                        width: (pageLoader.width - 14 * (cols - 1)) / cols
                        height: 176
                        radius: 16
                        color: Qt.rgba(1, 1, 1, 0.05)
                        IconImage {
                            id: bIcon
                            anchors { left: parent.left; top: parent.top; margins: 16 }
                            implicitSize: 44
                            source: Quickshell.iconPath(bc.modelData.icon, "application-x-executable")
                        }
                        Column {
                            anchors { left: parent.left; right: parent.right; top: bIcon.bottom; margins: 16; topMargin: 10 }
                            spacing: 4
                            Text { text: bc.modelData.name; color: win.theme.text; font { family: win.theme.font; pixelSize: 15; weight: Font.DemiBold } }
                            Text {
                                width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight
                                text: bc.modelData.summary
                                color: win.theme.textDim
                                font { family: win.theme.font; pixelSize: 12 }
                            }
                        }
                        JobButton {
                            anchors { right: parent.right; top: parent.top; margins: 16 }
                            jobId: "bundle:" + bc.modelData.id
                            done: !!bc.st && bc.st.installed
                            onStart: win.enqueue("bundle", { id: "bundle:" + bc.modelData.id, bundle: bc.modelData.id, name: bc.modelData.name })
                        }
                        Text {
                            visible: !!bc.st && bc.st.unavailable.length > 0
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 16; bottomMargin: 10 }
                            elide: Text.ElideRight
                            text: "Not available on this device: " + (bc.st ? bc.st.unavailable.map(id => (win.app(id) || { name: id }).name).join(", ") : "")
                            color: "#f0cf8a"
                            font { family: win.theme.font; pixelSize: 10 }
                        }
                    }
                }
            }

            Text {
                width: pageLoader.width
                wrapMode: Text.Wrap
                text: win.nonfree
                    ? "Debian's contrib and non-free sections are enabled."
                    : "Some drivers, firmware and the Microsoft fonts come from Debian's non-free sections. They're enabled only when you install one of them, after asking for your password."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 12 }
            }
        }
    }

    Component {
        id: discoverPage
        Column {
            spacing: 18
            Text {
                text: "Discover"
                color: win.theme.text
                font { family: win.theme.font; pixelSize: 26; weight: Font.Bold }
            }
            Text {
                visible: !win.online
                text: "You're offline. Connect to the internet to install apps."
                color: "#ffcf8a"
                font { family: win.theme.font; pixelSize: 13 }
            }
            // Featured: the first three available on this device.
            Row {
                spacing: 14
                Repeater {
                    model: win.catalog.featured.map(id => win.app(id))
                        .filter(a => a && (!win.state[a.id] || win.state[a.id].available || win.state[a.id].installed))
                        .slice(0, Math.min(3, win.columns))
                    Rectangle {
                        id: hero
                        required property var modelData
                        width: (pageLoader.width - 14 * (Math.min(3, win.columns) - 1)) / Math.min(3, win.columns)
                        height: 168
                        radius: 18
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.30) }
                            GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.04) }
                        }
                        IconImage {
                            id: hi
                            anchors { left: parent.left; top: parent.top; margins: 18 }
                            implicitSize: 64
                            source: win.iconFor(hero.modelData)
                            mipmap: true
                        }
                        Column {
                            anchors { left: parent.left; right: parent.right; top: hi.bottom; margins: 18; topMargin: 10 }
                            Text { text: hero.modelData.name; color: win.theme.text; font { family: win.theme.font; pixelSize: 17; weight: Font.Bold } }
                            Text { width: parent.width; text: hero.modelData.summary; elide: Text.ElideRight; color: win.theme.textDim; font { family: win.theme.font; pixelSize: 12 } }
                        }
                        AppControl { app: hero.modelData; anchors { right: parent.right; top: parent.top; margins: 18 } }
                    }
                }
            }
            Repeater {
                model: win.catalog.categories
                Column {
                    required property var modelData
                    width: pageLoader.width
                    spacing: 10
                    SectionTitle {
                        text: modelData.name
                        action: "See all"
                        onActionClicked: win.page = modelData.id
                    }
                    Grid {
                        columns: win.columns
                        spacing: 14
                        Repeater {
                            model: win.appsIn(modelData.id).slice(0, win.columns * 2)
                            AppCard { required property var modelData; app: modelData; width: (pageLoader.width - 14 * (win.columns - 1)) / win.columns }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: categoryPage
        Column {
            spacing: 14
            readonly property var cat: win.catalog.categories.find(c => c.id === win.page) || { name: "" }
            Text {
                text: parent.cat.name
                color: win.theme.text
                font { family: win.theme.font; pixelSize: 26; weight: Font.Bold }
            }
            Grid {
                columns: win.columns
                spacing: 14
                Repeater {
                    model: win.appsIn(win.page)
                    AppCard { required property var modelData; app: modelData; width: (pageLoader.width - 14 * (win.columns - 1)) / win.columns }
                }
            }
        }
    }

    Component {
        id: searchPage
        Column {
            spacing: 14
            Text {
                text: win.searchResults.length ? "Results for “" + win.query + "”" : "No apps match “" + win.query + "”"
                color: win.theme.text
                font { family: win.theme.font; pixelSize: 22; weight: Font.Bold }
            }
            Grid {
                columns: win.columns
                spacing: 14
                Repeater {
                    model: win.searchResults
                    AppCard { required property var modelData; app: modelData; width: (pageLoader.width - 14 * (win.columns - 1)) / win.columns }
                }
            }
        }
    }

    Component {
        id: installedPage
        Column {
            spacing: 16
            Text {
                text: "Installed"
                color: win.theme.text
                font { family: win.theme.font; pixelSize: 26; weight: Font.Bold }
            }

            // Updates
            Rectangle {
                width: pageLoader.width
                height: 76
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.05)
                readonly property int total: win.updates.flatpak + win.updates.system + (win.updates.firmware || 0)
                readonly property bool updating: !!(win.current && win.current.op === "update")
                Text {
                    id: upIcon
                    anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                    text: parent.total ? "system_update_alt" : "verified"
                    color: parent.total ? win.theme.accent : "#8fd6a0"
                    font { family: win.theme.iconFont; pixelSize: 30 }
                }
                Column {
                    anchors { left: upIcon.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                    Text {
                        text: parent.parent.updating ? (win.progressStatus || "Updating…") + "  " + Math.round(win.progress * 100) + "%"
                            : parent.parent.total ? parent.parent.total + (parent.parent.total === 1 ? " update available" : " updates available")
                            : "Everything is up to date"
                        color: win.theme.text
                        font { family: win.theme.font; pixelSize: 15; weight: Font.DemiBold }
                    }
                    Text {
                        visible: parent.parent.total > 0 && !parent.parent.updating
                        text: [win.updates.flatpak ? win.updates.flatpak + " app" + (win.updates.flatpak > 1 ? "s" : "") : "",
                               win.updates.system ? win.updates.system + " system package" + (win.updates.system > 1 ? "s" : "") : "",
                               win.updates.firmware ? win.updates.firmware + " firmware" : ""]
                              .filter(s => s).join(" · ")
                        color: win.theme.textDim
                        font { family: win.theme.font; pixelSize: 12 }
                    }
                }
                ActionButton {
                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    visible: parent.total > 0 && !parent.updating
                    text: "Update All"; primary: true
                    onClicked: win.enqueue("update", { id: "__update__", source: "", name: "Updates" })
                }
                ActionButton {
                    anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                    visible: parent.total === 0
                    text: "Check"
                    onClicked: { win.refreshUpdates(); refreshQuery.running = true; }
                }
            }

            SectionTitle { text: "Apps from Flathub" }
            Text {
                visible: win.installedApps.length === 0
                text: "No Flathub apps yet. Find some in Discover."
                color: win.theme.textDim
                font { family: win.theme.font; pixelSize: 13 }
            }
            Repeater {
                model: win.installedApps
                Rectangle {
                    id: row
                    required property var modelData
                    readonly property var catalogApp: Object.assign({}, win.app(modelData.id) || { id: modelData.id, source: "flathub", name: modelData.name, summary: modelData.summary }, { installedHint: true })
                    width: pageLoader.width; height: 60; radius: 12
                    color: Qt.rgba(1, 1, 1, 0.04)
                    IconImage {
                        id: ri
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        implicitSize: 36
                        source: row.modelData.icon ? "file://" + row.modelData.icon : Quickshell.iconPath(row.modelData.id, "application-x-executable")
                    }
                    Column {
                        anchors { left: ri.right; leftMargin: 12; right: rctl.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        Text { text: row.modelData.name; color: win.theme.text; font { family: win.theme.font; pixelSize: 13; weight: Font.DemiBold } }
                        Text {
                            width: parent.width; elide: Text.ElideRight
                            text: (row.modelData.scope === "system" ? "Built in" : "Installed by you") + " · " + (row.modelData.size / 1e6).toFixed(0) + " MB"
                            color: win.theme.textDim; font { family: win.theme.font; pixelSize: 11 }
                        }
                    }
                    AppControl {
                        id: rctl
                        app: row.catalogApp
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    }
                }
            }

            SectionTitle { text: "System apps from Debian"; visible: debs.count > 0 }
            Repeater {
                id: debs
                model: win.catalog.apps.filter(a => a.source === "debian" && win.state[a.id] && win.state[a.id].installed)
                AppCard { required property var modelData; app: modelData; width: pageLoader.width }
            }
        }
    }
}
