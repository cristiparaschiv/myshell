import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Networking

// First-run setup ("Welcome"): shown once per account after the first unlock.
// Every choice is written to the Settings service straight away (so it applies
// live) and can be changed later in Settings. "Skip" is always available.
FloatingWindow {
    id: win

    required property var settings
    property var theme
    property string userName: ""
    property string realName: ""

    title: "Welcome"
    implicitWidth: 760
    implicitHeight: 560
    minimumSize: Qt.size(700, 520)
    color: "#141726"
    visible: false

    readonly property var steps: ["welcome", "network", "location", "look", "picture", "backups", "done"]
    property int step: 0
    readonly property string stepId: steps[step]

    function show() { step = 0; visible = false; visible = true; }
    function next() { if (step < steps.length - 1) step++; else finish(); }
    function back() { if (step > 0) step--; }
    function finish() { settings.setupDone = true; visible = false; }

    readonly property string firstName: (realName || userName).split(" ")[0]

    // ---- shared pieces ----------------------------------------------------------
    component Title: Text {
        width: parent ? parent.width : 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: win.theme.text
        font { family: win.theme.font; pixelSize: 26; weight: Font.DemiBold }
    }
    component Sub: Text {
        width: parent ? parent.width : 0
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: win.theme.textDim
        font { family: win.theme.font; pixelSize: 14 }
        lineHeight: 1.2
    }
    component Button: Rectangle {
        id: btn
        property string text: ""
        property bool primary: false
        signal clicked()
        width: Math.max(120, bl.implicitWidth + 36); height: 38; radius: 10
        opacity: enabled ? 1 : 0.45
        color: primary ? win.theme.accent : Qt.rgba(1, 1, 1, bh.hovered ? 0.14 : 0.08)
        Text {
            id: bl
            anchors.centerIn: parent
            text: btn.text
            color: btn.primary ? "#0b0e1c" : win.theme.text
            font { family: win.theme.font; pixelSize: 14; weight: Font.DemiBold }
        }
        HoverHandler { id: bh; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: btn.clicked() }
    }
    component Badge: Rectangle {
        property string icon: ""
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined
        width: 72; height: 72; radius: 22
        color: Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.16)
        Text { anchors.centerIn: parent; text: parent.icon; color: win.theme.accent; font { family: win.theme.iconFont; pixelSize: 38 } }
    }
    component Field: Rectangle {
        property alias text: input.text
        property alias input: input
        property string placeholder: ""
        property bool password: false
        signal accepted()
        width: 340; height: 40; radius: 10
        color: Qt.rgba(1, 1, 1, 0.07)
        border.color: input.activeFocus ? win.theme.accent : Qt.rgba(1, 1, 1, 0.12)
        TextInput {
            id: input
            anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
            verticalAlignment: TextInput.AlignVCenter
            color: win.theme.text
            echoMode: parent.password ? TextInput.Password : TextInput.Normal
            font { family: win.theme.font; pixelSize: 14 }
            clip: true
            onAccepted: parent.accepted()
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !parent.text && !parent.activeFocus
                text: parent.parent.placeholder
                color: win.theme.textDim
                font: parent.font
            }
        }
    }

    // ---- frame ------------------------------------------------------------------
    // Progress dots
    Row {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 22 }
        spacing: 8
        Repeater {
            model: win.steps.length
            Rectangle {
                required property int index
                width: index === win.step ? 22 : 8; height: 8; radius: 4
                color: index <= win.step ? win.theme.accent : Qt.rgba(1, 1, 1, 0.18)
                Behavior on width { NumberAnimation { duration: 180 } }
            }
        }
    }

    Loader {
        id: stepLoader
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: footer.top; margins: 48; topMargin: 64; bottomMargin: 12 }
        sourceComponent: ({ welcome: welcomeStep, network: networkStep, location: locationStep, look: lookStep,
                            picture: pictureStep, backups: backupsStep, done: doneStep })[win.stepId]
        // Gentle fade between steps.
        onSourceComponentChanged: fade.restart()
        NumberAnimation { id: fade; target: stepLoader.item; property: "opacity"; from: 0; to: 1; duration: 220 }
    }

    Item {
        id: footer
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 28 }
        height: 40
        visible: win.stepId !== "welcome" && win.stepId !== "done"
        Text {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            text: "Back"
            color: backH.hovered ? win.theme.text : win.theme.textDim
            font { family: win.theme.font; pixelSize: 14 }
            HoverHandler { id: backH; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: win.back() }
        }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 14
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Skip setup"
                color: skipH.hovered ? win.theme.text : win.theme.textDim
                font { family: win.theme.font; pixelSize: 13 }
                HoverHandler { id: skipH; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: win.finish() }
            }
            Button { text: "Continue"; primary: true; onClicked: win.next() }
        }
    }

    // ---- 1. welcome ---------------------------------------------------------------
    Component {
        id: welcomeStep
        Item {
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 16
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 96; height: 96
                    Avatar { anchors.fill: parent; size: 96; userName: win.userName; realName: win.realName }
                }
                Title { text: "Welcome, " + win.firstName }
                Sub { text: "Let's get a few things ready: your network, location, look and backups.\nIt takes about a minute, and you can change everything later in Settings." }
                Item { width: 1; height: 12 }
                Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Get Started"; primary: true; onClicked: win.next() }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Skip for now"
                    color: sk.hovered ? win.theme.text : win.theme.textDim
                    font { family: win.theme.font; pixelSize: 13 }
                    HoverHandler { id: sk; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: win.finish() }
                }
            }
        }
    }

    // ---- 2. network -----------------------------------------------------------------
    Component {
        id: networkStep
        Item {
            id: ns
            readonly property var devices: Networking.devices ? Networking.devices.values : []
            readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) || null
            readonly property var wired: devices.find(d => d.type === DeviceType.Wired) || null
            readonly property var nets: wifi && wifi.networks
                ? wifi.networks.values.slice().sort((a, b) => b.signalStrength - a.signalStrength).slice(0, 7) : []
            readonly property var joined: nets.find(n => n.connected) || null
            readonly property bool online: !!joined || !!(wired && wired.connected)
            property string askingFor: ""
            property string error: ""
            Process {
                id: join
                stderr: StdioCollector { id: joinErr }
                onExited: code => {
                    if (code === 0) { ns.askingFor = ""; ns.error = ""; }
                    else ns.error = joinErr.text.includes("Secrets were required") || joinErr.text.includes("802-11-wireless-security")
                        ? "Wrong password." : "Couldn't join that network.";
                }
            }
            function pick(n) {
                error = "";
                if (n.connected) return;
                if (n.known || n.security === WifiSecurityType.Open) { n.connect(); return; }
                askingFor = n.name;
            }
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 12
                Badge { icon: ns.wifi ? "wifi" : "lan" }
                Title { text: "Get connected" }
                Sub {
                    text: ns.joined ? "You're connected to “" + ns.joined.name + "”."
                        : (ns.wired && ns.wired.connected) ? "You're connected with a cable. You're all set."
                        : ns.wifi ? "Choose a Wi-Fi network." : "Plug in a network cable, or continue and connect later from the Control Center."
                }
                Column {
                    visible: !!ns.wifi && ns.askingFor === ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 420
                    spacing: 4
                    Repeater {
                        model: ns.nets
                        Rectangle {
                            required property var modelData
                            width: parent.width; height: 40; radius: 10
                            color: modelData.connected ? Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.16)
                                                       : Qt.rgba(1, 1, 1, nh.hovered ? 0.08 : 0.04)
                            Text {
                                id: nIcon
                                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                text: modelData.signalStrength > 0.66 ? "signal_wifi_4_bar" : modelData.signalStrength > 0.33 ? "network_wifi_2_bar" : "network_wifi_1_bar"
                                color: win.theme.text
                                font { family: win.theme.iconFont; pixelSize: 18 }
                            }
                            Text {
                                anchors { left: nIcon.right; leftMargin: 10; right: lockIcon.left; verticalCenter: parent.verticalCenter }
                                text: modelData.name; elide: Text.ElideRight
                                color: win.theme.text
                                font { family: win.theme.font; pixelSize: 13; weight: modelData.connected ? Font.DemiBold : Font.Normal }
                            }
                            Text {
                                id: lockIcon
                                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                text: modelData.connected ? "check" : modelData.security === WifiSecurityType.Open ? "" : "lock"
                                color: win.theme.textDim
                                font { family: win.theme.iconFont; pixelSize: 16 }
                            }
                            HoverHandler { id: nh; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: ns.pick(modelData) }
                        }
                    }
                }
                Column {
                    visible: ns.askingFor !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Password for “" + ns.askingFor + "”"; color: win.theme.text; font { family: win.theme.font; pixelSize: 13 } }
                    Field {
                        id: pw
                        password: true; placeholder: "Password"
                        onAccepted: { join.command = ["nmcli", "--wait", "20", "device", "wifi", "connect", ns.askingFor, "password", text]; join.running = true; }
                        onVisibleChanged: if (visible) { text = ""; input.forceActiveFocus(); }
                    }
                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 8
                        Button { text: "Cancel"; onClicked: ns.askingFor = "" }
                        Button { text: join.running ? "Joining…" : "Join"; primary: true; enabled: !join.running && pw.text.length > 0; onClicked: pw.accepted() }
                    }
                }
                Text {
                    visible: ns.error !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: ns.error; color: "#ffb4b4"
                    font { family: win.theme.font; pixelSize: 12 }
                }
            }
        }
    }

    // ---- 3. location --------------------------------------------------------------
    Component {
        id: locationStep
        Item {
            id: ls
            property var results: []
            property string status: ""
            function choose(name, lat, lon) {
                win.settings.locationName = name;
                win.settings.latitude = lat;
                win.settings.longitude = lon;
                results = []; status = "";
            }
            Process {
                id: geo
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const r = JSON.parse(text).results || [];
                            ls.results = r.slice(0, 5).map(x => ({ name: x.name, detail: [x.admin1, x.country].filter(v => v).join(", "), lat: x.latitude, lon: x.longitude }));
                            ls.status = r.length ? "" : "No places found.";
                        } catch (e) { ls.status = "Search failed. Are you online?"; }
                    }
                }
            }
            Process {
                id: ipgeo
                command: ["curl", "-fsS", "--max-time", "10", "https://ipapi.co/json/"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            const d = JSON.parse(text);
                            if (d.latitude === undefined) throw 0;
                            ls.choose(d.city || d.region || "Current location", d.latitude, d.longitude);
                        } catch (e) { ls.status = "Couldn't detect your location."; }
                    }
                }
            }
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 12
                Badge { icon: "location_on" }
                Title { text: "Where are you?" }
                Sub { text: "Used for the weather, Night Light (sunset to sunrise) and the wallpaper following the time of day." }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !!win.settings.locationName
                    text: "✓  " + win.settings.locationName
                    color: "#8fd6a0"
                    font { family: win.theme.font; pixelSize: 15; weight: Font.DemiBold }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Field {
                        id: city
                        placeholder: "Search for a city"
                        onAccepted: {
                            if (!text.trim()) return;
                            ls.status = "Searching…";
                            geo.command = ["curl", "-fsS", "--max-time", "10", "-G", "https://geocoding-api.open-meteo.com/v1/search",
                                           "--data-urlencode", "name=" + text.trim(), "-d", "count=5", "-d", "language=en"];
                            geo.running = true;
                        }
                    }
                    Button { text: ipgeo.running ? "Detecting…" : "Detect"; onClicked: { ls.status = ""; ipgeo.running = true; } }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 420
                    spacing: 4
                    Repeater {
                        model: ls.results
                        Rectangle {
                            required property var modelData
                            width: parent.width; height: 40; radius: 10
                            color: Qt.rgba(1, 1, 1, rh.hovered ? 0.08 : 0.04)
                            Text {
                                anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
                                text: modelData.name + "  <font color='#99a0b8'>" + modelData.detail + "</font>"
                                textFormat: Text.StyledText
                                color: win.theme.text
                                font { family: win.theme.font; pixelSize: 13 }
                            }
                            HoverHandler { id: rh; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: { ls.choose(modelData.name, modelData.lat, modelData.lon); city.text = ""; } }
                        }
                    }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: ls.status !== ""
                    text: ls.status; color: win.theme.textDim
                    font { family: win.theme.font; pixelSize: 12 }
                }
            }
        }
    }

    // ---- 4. look ------------------------------------------------------------------
    Component {
        id: lookStep
        Item {
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 14
                Title { text: "Make it yours" }
                Sub { text: "Pick a wallpaper; folders, highlights and the lock screen follow its colours." }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10
                    Repeater {
                        model: Palettes.presets
                        Column {
                            required property var modelData
                            spacing: 6
                            Rectangle {
                                width: 116; height: 74; radius: 10
                                color: "black"; clip: true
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
                            Text { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.name; color: win.theme.text; font { family: win.theme.font; pixelSize: 12 } }
                        }
                    }
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Accent colour"; color: win.theme.textDim; font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold } }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 12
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
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "Icons"; color: win.theme.textDim; font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold } }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Repeater {
                        model: [{ id: "papirus", name: "Papirus" }, { id: "whitesur", name: "WhiteSur" },
                                { id: "colloid", name: "Colloid" }, { id: "tela", name: "Tela Circle" }]
                        Rectangle {
                            required property var modelData
                            readonly property bool on: win.settings.iconTheme === modelData.id
                            width: il.implicitWidth + 28; height: 32; radius: 16
                            color: on ? Qt.rgba(win.theme.accent.r, win.theme.accent.g, win.theme.accent.b, 0.2) : Qt.rgba(1, 1, 1, 0.06)
                            border.color: on ? win.theme.accent : "transparent"
                            Text { id: il; anchors.centerIn: parent; text: modelData.name; color: win.theme.text; font { family: win.theme.font; pixelSize: 12 } }
                            TapHandler { onTapped: win.settings.iconTheme = modelData.id }
                        }
                    }
                }
            }
        }
    }

    // ---- 5. picture ---------------------------------------------------------------
    Component {
        id: pictureStep
        Item {
            id: ps
            property string uid: ""
            property var pictures: []
            property int rev: 0
            Process { running: true; command: ["id", "-u"]; stdout: StdioCollector { onStreamFinished: ps.uid = text.trim() } }
            Process {
                running: true
                command: ["sh", "-c", "find /usr/local/share/myshell/avatars \"$HOME/Pictures\" -maxdepth 2 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) 2>/dev/null | head -14"]
                stdout: StdioCollector { onStreamFinished: ps.pictures = text.split("\n").filter(l => l) }
            }
            Process { id: setIcon; onExited: ps.rev++ }
            function choose(path) {
                setIcon.command = ["gdbus", "call", "--system", "--dest", "org.freedesktop.Accounts",
                    "--object-path", "/org/freedesktop/Accounts/User" + uid,
                    "--method", "org.freedesktop.Accounts.User.SetIconFile", path];
                setIcon.running = true;
            }
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 14
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 88; height: 88
                    Avatar { anchors.fill: parent; size: 88; userName: win.userName; realName: win.realName; revision: ps.rev }
                }
                Title { text: "Choose a picture" }
                Sub { text: "Shown on the lock screen and the login screen." }
                Flow {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(parent.width, 7 * 68)
                    spacing: 12
                    Repeater {
                        model: ps.pictures
                        Item {
                            required property string modelData
                            width: 56; height: 56
                            ClippingRectangle {
                                anchors.fill: parent; radius: 28
                                Image { anchors.fill: parent; source: "file://" + modelData; sourceSize: Qt.size(112, 112); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                            }
                            Rectangle { anchors.fill: parent; radius: 28; color: "transparent"; border.color: ph.hovered ? win.theme.accent : "transparent"; border.width: 2 }
                            HoverHandler { id: ph; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: ps.choose(modelData) }
                        }
                    }
                }
            }
        }
    }

    // ---- 6. backups ---------------------------------------------------------------
    Component {
        id: backupsStep
        Item {
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 14
                Badge { icon: "backup" }
                Title { text: "Keep your files safe" }
                Sub { text: "Back up your home folder automatically to an external drive, a folder or a network server. Backups are encrypted if you set a password." }
                Item { width: 1; height: 6 }
                Button {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Set Up Backups…"; primary: true
                    onClicked: Quickshell.execDetached(["deja-dup"])
                }
                Sub { text: "Or later, in Settings → Backups."; font.pixelSize: 12 }
            }
        }
    }

    // ---- 7. done ------------------------------------------------------------------
    Component {
        id: doneStep
        Item {
            Column {
                anchors.centerIn: parent
                width: parent.width
                spacing: 16
                Badge { icon: "check" }
                Title { text: "You're all set" }
                Sub { text: "A few things worth knowing:" }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 8
                    Repeater {
                        model: [
                            { keys: "Super + D", text: "Find apps, files, settings; do maths" },
                            { keys: "Super + Shift + /", text: "See every keyboard shortcut" },
                            { keys: "Space", text: "Preview a file in Files (Quick Look)" },
                            { keys: "Super + Shift + V", text: "Clipboard history" },
                        ]
                        Row {
                            required property var modelData
                            spacing: 14
                            Rectangle {
                                width: 150; height: 28; radius: 7
                                color: Qt.rgba(1, 1, 1, 0.08)
                                Text { anchors.centerIn: parent; text: modelData.keys; color: win.theme.text; font { family: win.theme.font; pixelSize: 12; weight: Font.DemiBold } }
                            }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.text; color: win.theme.text; font { family: win.theme.font; pixelSize: 13 } }
                        }
                    }
                }
                Item { width: 1; height: 8 }
                Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Start Using"; primary: true; onClicked: win.finish() }
            }
        }
    }

    IpcHandler {
        target: "setup"
        function open(): void { win.show(); }
        function goTo(index: int): void { if (!win.visible) win.show(); win.step = Math.max(0, Math.min(index, win.steps.length - 1)); }
        function stepCount(): int { return win.steps.length; }
    }
}
