import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

// Control center: network, Bluetooth, Do Not Disturb, brightness, volume,
// now playing. Opens under its bar button; closes on outside click.
PopupWindow {
    id: cc

    property var theme
    property var notifications            // Notifications (for DND)
    property var tools                    // Tools
    property var settings                 // Settings (Night Light)
    property var plugins                  // PluginManager
    property var pluginApi

    function toggle(item) {
        if (visible) { visible = false; return; }
        anchor.item = item;
        wifiExpanded = false;
        brightness.refresh();
        visible = true;
    }

    anchor.edges: Edges.Bottom | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Left
    anchor.margins.top: 6
    grabFocus: true
    color: "transparent"
    implicitWidth: 340
    implicitHeight: content.implicitHeight + 24

    BackgroundEffect.blurRegion: Region { item: bg; radius: 20 }

    // ---- network ---------------------------------------------------------
    readonly property var devices: Networking.devices ? Networking.devices.values : []
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) || null
    readonly property var wired: devices.find(d => d.type === DeviceType.Wired) || null
    readonly property var wifiNetworks: wifi && wifi.networks
        ? wifi.networks.values.slice().sort((a, b) => b.signalStrength - a.signalStrength) : []
    readonly property var wifiConnected: wifiNetworks.find(n => n.connected) || null
    property bool wifiExpanded: false
    // Secured network we're asking a password for ("" = none).
    property string passwordFor: ""
    property string wifiError: ""
    function joinWifi(net) {
        wifiError = "";
        if (net.connected) return;
        if (net.known || net.security === WifiSecurityType.Open) { net.connect(); return; }
        passwordFor = net.name;
    }
    Process {
        id: nmJoin
        property string ssid: ""
        stdout: StdioCollector {}
        stderr: StdioCollector { id: nmErr }
        onExited: code => {
            if (code === 0) { cc.passwordFor = ""; cc.wifiError = ""; }
            else cc.wifiError = nmErr.text.includes("Secrets were required") || nmErr.text.includes("802-11-wireless-security")
                ? "Wrong password" : "Couldn't join “" + ssid + "”";
        }
    }
    function submitWifiPassword(pw) {
        nmJoin.ssid = passwordFor;
        nmJoin.command = ["nmcli", "--wait", "20", "device", "wifi", "connect", passwordFor, "password", pw];
        nmJoin.running = true;
    }

    // ---- bluetooth ---------------------------------------------------------
    readonly property var bt: Bluetooth.defaultAdapter
    readonly property var btConnected: bt && bt.devices ? bt.devices.values.filter(d => d.connected) : []
    property bool btExpanded: false
    // Scan while the device list is open.
    onBtExpandedChanged: if (bt && bt.enabled) bt.discovering = btExpanded
    onVisibleChanged: if (!visible && btExpanded) btExpanded = false
    // Connected, then paired, then nearby (named devices only).
    readonly property var btDevices: !bt || !bt.devices ? [] : bt.devices.values
        .filter(d => d.connected || d.paired || (d.name && d.name !== d.address))
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))
    function btActivate(d) {
        if (d.connected) d.disconnect();
        else if (d.paired) d.connect();
        else { pairing.target = d; d.pair(); }
    }
    // After pairing: trust (so it reconnects by itself) and connect.
    Connections {
        id: pairing
        target: null
        function onPairedChanged() {
            if (target && target.paired) { target.trusted = true; target.connect(); target = null; }
        }
    }

    // ---- audio -------------------------------------------------------------
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: cc.sink ? [cc.sink] : [] }
    // Devices and per-app streams (for the expanded sound section).
    property bool soundExpanded: false
    readonly property var nodes: Pipewire.nodes.values.filter(n => n.audio)
    readonly property var outputs: nodes.filter(n => !(n.type & PwNodeType.Stream) && (n.type & PwNodeType.Sink))
    readonly property var inputs: nodes.filter(n => !(n.type & PwNodeType.Stream) && (n.type & PwNodeType.Source) && !(n.type & PwNodeType.Sink))
    readonly property var appStreams: nodes.filter(n => (n.type & PwNodeType.Stream) && (n.type & PwNodeType.Sink))
    PwObjectTracker { objects: cc.soundExpanded ? cc.appStreams : [] }
    function nodeName(n) { return n.description || n.nickname || n.name; }
    function streamName(n) {
        const p = n.properties || {};
        return p["application.name"] || p["media.name"] || n.name;
    }

    // ---- media -------------------------------------------------------------
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values[0] || null

    // ---- brightness (brightnessctl; hidden without a backlight) -------------
    QtObject {
        id: brightness
        property bool available: false
        property real value: 0
        function refresh() { reader.running = true; }
        function set(v) {
            value = v;
            Quickshell.execDetached(["brightnessctl", "-q", "-c", "backlight", "set", Math.round(Math.max(0.01, v) * 100) + "%"]);
        }
    }
    Process {
        id: reader
        command: ["brightnessctl", "-m", "-c", "backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                // name,class,current,percent%,max
                const f = text.trim().split(",");
                brightness.available = f.length >= 5 && f[1] === "backlight";
                if (brightness.available) brightness.value = parseInt(f[2]) / parseInt(f[4]);
            }
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: 20
        color: cc.theme.glassStrong
        border.color: cc.theme.glassBorder
        border.width: 1

        Column {
            id: content
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 10

            // Tiles
            Grid {
                width: parent.width
                columns: 2
                columnSpacing: 8
                rowSpacing: 8

                Tile {
                    width: (parent.width - 8) / 2
                    theme: cc.theme
                    icon: cc.wifi ? (Networking.wifiEnabled ? "wifi" : "wifi_off") : "lan"
                    title: cc.wifi ? "Wi-Fi" : "Network"
                    subtitle: cc.wifi
                        ? (!Networking.wifiEnabled ? "Off" : cc.wifiConnected ? cc.wifiConnected.name : "Not connected")
                        : cc.wired ? (cc.wired.connected ? "Ethernet" : "Disconnected") : "Unavailable"
                    active: cc.wifi ? Networking.wifiEnabled : !!(cc.wired && cc.wired.connected)
                    available: !!(cc.wifi || cc.wired)
                    expandable: !!cc.wifi && Networking.wifiEnabled
                    expanded: cc.wifiExpanded
                    onToggled: if (cc.wifi) Networking.wifiEnabled = !Networking.wifiEnabled
                    onExpand: cc.wifiExpanded = !cc.wifiExpanded
                }

                Tile {
                    width: (parent.width - 8) / 2
                    theme: cc.theme
                    icon: cc.bt && cc.bt.enabled ? (cc.btConnected.length ? "bluetooth_connected" : "bluetooth") : "bluetooth_disabled"
                    title: "Bluetooth"
                    subtitle: !cc.bt ? "Unavailable"
                        : !cc.bt.enabled ? "Off"
                        : cc.btConnected.length ? cc.btConnected.map(d => d.name).join(", ") : "On"
                    active: !!(cc.bt && cc.bt.enabled)
                    available: !!cc.bt
                    expandable: !!(cc.bt && cc.bt.enabled)
                    expanded: cc.btExpanded
                    onToggled: cc.bt.enabled = !cc.bt.enabled
                    onExpand: { cc.btExpanded = !cc.btExpanded; cc.wifiExpanded = false; }
                }

                Tile {
                    width: (parent.width - 8) / 2
                    theme: cc.theme
                    icon: "do_not_disturb_on"
                    title: "Do Not Disturb"
                    subtitle: cc.notifications.dnd ? "On" : "Off"
                    active: cc.notifications.dnd
                    onToggled: cc.notifications.dnd = !cc.notifications.dnd
                }

                Tile {
                    width: (parent.width - 8) / 2
                    theme: cc.theme
                    icon: "nights_stay"
                    title: "Night Light"
                    subtitle: !cc.settings ? "" : !cc.settings.nightLight ? "Off" : "Sunset to sunrise"
                    active: !!cc.settings && cc.settings.nightLight
                    onToggled: cc.settings.nightLight = !cc.settings.nightLight
                }

                Tile {
                    width: (parent.width - 8) / 2
                    theme: cc.theme
                    icon: "coffee"
                    title: "Keep Awake"
                    subtitle: cc.tools && cc.tools.keepAwake ? "Won't lock or sleep" : "Off"
                    active: !!cc.tools && cc.tools.keepAwake
                    onToggled: cc.tools.keepAwake = !cc.tools.keepAwake
                }

                Tile {
                    width: (parent.width - 8) / 2
                    theme: cc.theme
                    icon: "videocam"
                    title: "Record Screen"
                    subtitle: cc.tools && cc.tools.recording ? "Recording — click to stop" : "Saves to Videos"
                    active: !!cc.tools && cc.tools.recording
                    onToggled: { cc.visible = false; cc.tools.toggleRecording(); }
                }
            }

            // Tools row
            Row {
                width: parent.width
                spacing: 8
                Repeater {
                    model: [
                        { icon: "screenshot_monitor", label: "Screenshot", run: () => cc.tools.screenshot() },
                        { icon: "colorize", label: "Pick Colour", run: () => cc.tools.pickColor() },
                        { icon: "text_fields", label: "Copy Text", run: () => cc.tools.copyText() },
                    ]
                    Rectangle {
                        required property var modelData
                        width: (parent.width - 16) / 3
                        height: 58
                        radius: 14
                        color: th.hovered ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)
                        Column {
                            anchors.centerIn: parent
                            spacing: 3
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.icon
                                color: cc.theme.text
                                font { family: cc.theme.iconFont; pixelSize: 20 }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.label
                                color: cc.theme.textDim
                                font { family: cc.theme.font; pixelSize: 11 }
                            }
                        }
                        HoverHandler { id: th }
                        // Close first so the panel isn't in the screenshot / selection.
                        TapHandler { onTapped: { cc.visible = false; toolDelay.run = modelData.run; toolDelay.restart(); } }
                    }
                }
            }
            Timer { id: toolDelay; property var run: null; interval: 250; onTriggered: if (run) run() }

            // Wi-Fi networks (expanded)
            Column {
                visible: cc.wifiExpanded && cc.wifiNetworks.length > 0
                width: parent.width
                spacing: 2
                Repeater {
                    model: cc.wifiNetworks.slice(0, 8)
                    Rectangle {
                        required property var modelData
                        width: parent.width
                        height: 32
                        radius: 8
                        color: netHover.hovered ? cc.theme.hover : "transparent"
                        Text {
                            id: sig
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            text: modelData.signalStrength > 0.66 ? "network_wifi" : modelData.signalStrength > 0.33 ? "network_wifi_2_bar" : "network_wifi_1_bar"
                            color: cc.theme.text
                            font { family: cc.theme.iconFont; pixelSize: 16 }
                        }
                        Text {
                            anchors { left: sig.right; leftMargin: 8; right: state.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            text: modelData.name
                            elide: Text.ElideRight
                            color: cc.theme.text
                            font { family: cc.theme.font; pixelSize: 13; weight: modelData.connected ? Font.DemiBold : Font.Normal }
                        }
                        Text {
                            id: state
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            text: modelData.connected ? "check" : modelData.security !== WifiSecurityType.Open && !modelData.known ? "lock" : ""
                            color: cc.theme.textDim
                            font { family: cc.theme.iconFont; pixelSize: 15 }
                        }
                        HoverHandler { id: netHover }
                        TapHandler { onTapped: cc.joinWifi(modelData) }
                    }
                }
            }

            // Bluetooth devices (expanded)
            Column {
                visible: cc.btExpanded
                width: parent.width
                spacing: 2
                Text {
                    text: cc.bt && cc.bt.discovering ? "Looking for devices…" : "Devices"
                    color: cc.theme.textDim
                    font { family: cc.theme.font; pixelSize: 11; weight: Font.DemiBold }
                    bottomPadding: 2
                }
                Repeater {
                    model: cc.btDevices.slice(0, 10)
                    Rectangle {
                        id: devRow
                        required property var modelData
                        width: parent.width
                        height: 40
                        radius: 8
                        color: devHover.hovered ? cc.theme.hover : "transparent"
                        IconImage {
                            id: devIcon
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            implicitSize: 22
                            source: Quickshell.iconPath(devRow.modelData.icon || "bluetooth", "bluetooth")
                        }
                        Column {
                            anchors { left: devIcon.right; leftMargin: 10; right: devState.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            Text {
                                width: parent.width
                                text: devRow.modelData.name || devRow.modelData.address
                                elide: Text.ElideRight
                                color: cc.theme.text
                                font { family: cc.theme.font; pixelSize: 13; weight: devRow.modelData.connected ? Font.DemiBold : Font.Normal }
                            }
                            Text {
                                width: parent.width
                                text: devRow.modelData.pairing ? "Pairing…"
                                    : devRow.modelData.connected ? "Connected" + (devRow.modelData.batteryAvailable ? " · " + Math.round(devRow.modelData.battery * 100) + "%" : "")
                                    : devRow.modelData.paired ? "Not connected" : "Click to pair"
                                color: cc.theme.textDim
                                font { family: cc.theme.font; pixelSize: 11 }
                            }
                        }
                        Text {
                            id: devState
                            anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                            text: devRow.modelData.connected ? "link_off" : devRow.modelData.paired ? "link" : "add"
                            color: cc.theme.textDim
                            font { family: cc.theme.iconFont; pixelSize: 18 }
                        }
                        HoverHandler { id: devHover }
                        TapHandler { onTapped: cc.btActivate(devRow.modelData) }
                    }
                }
                Text {
                    visible: cc.btDevices.length === 0
                    text: "No devices nearby. Make sure yours is in pairing mode."
                    color: cc.theme.textDim
                    font { family: cc.theme.font; pixelSize: 12 }
                    topPadding: 4; bottomPadding: 4
                }
            }

            // Password for a secured network
            Rectangle {
                visible: cc.wifiExpanded && cc.passwordFor !== ""
                width: parent.width
                height: pwCol.implicitHeight + 16
                radius: 12
                color: Qt.rgba(1, 1, 1, 0.07)
                onVisibleChanged: if (visible) { wifiPw.text = ""; wifiPw.forceActiveFocus(); }
                Column {
                    id: pwCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                    spacing: 6
                    Text {
                        text: "Password for “" + cc.passwordFor + "”"
                        color: cc.theme.text
                        font { family: cc.theme.font; pixelSize: 12; weight: Font.DemiBold }
                    }
                    Rectangle {
                        width: parent.width; height: 34; radius: 8
                        color: Qt.rgba(1, 1, 1, 0.08)
                        border.color: cc.wifiError ? Qt.rgba(1, 0.45, 0.45, 0.6) : Qt.rgba(1, 1, 1, 0.16)
                        TextInput {
                            id: wifiPw
                            anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: TextInput.Password
                            passwordCharacter: "●"
                            color: cc.theme.text
                            font { family: cc.theme.font; pixelSize: 13 }
                            enabled: !nmJoin.running
                            onAccepted: if (text.length) cc.submitWifiPassword(text)
                            Keys.onEscapePressed: cc.passwordFor = ""
                        }
                    }
                    Text {
                        visible: text !== ""
                        text: nmJoin.running ? "Connecting…" : cc.wifiError
                        color: nmJoin.running ? cc.theme.textDim : "#ffb3b3"
                        font { family: cc.theme.font; pixelSize: 11 }
                    }
                }
            }

            // Sliders
            Column {
                width: parent.width
                spacing: 8

                Text {
                    visible: brightness.available
                    text: "Display"
                    color: cc.theme.textDim
                    font { family: cc.theme.font; pixelSize: 12; weight: Font.DemiBold }
                }
                Slider {
                    visible: brightness.available
                    width: parent.width
                    theme: cc.theme
                    icon: "light_mode"
                    value: brightness.value
                    onMoved: v => brightness.set(v)
                }

                Item {
                    visible: !!(cc.sink && cc.sink.audio)
                    width: parent.width; height: 16
                    Text {
                        text: "Sound" + (cc.sink ? "  ·  " + cc.nodeName(cc.sink) : "")
                        width: parent.width - 30
                        elide: Text.ElideRight
                        color: cc.theme.textDim
                        font { family: cc.theme.font; pixelSize: 12; weight: Font.DemiBold }
                    }
                    Text {
                        anchors.right: parent.right
                        text: cc.soundExpanded ? "expand_less" : "expand_more"
                        color: cc.theme.textDim
                        font { family: cc.theme.iconFont; pixelSize: 18 }
                    }
                    TapHandler { onTapped: cc.soundExpanded = !cc.soundExpanded }
                }
                Slider {
                    visible: !!(cc.sink && cc.sink.audio)
                    width: parent.width
                    theme: cc.theme
                    icon: cc.sink && cc.sink.audio && (cc.sink.audio.muted || cc.sink.audio.volume === 0) ? "volume_off" : "volume_up"
                    value: cc.sink && cc.sink.audio && !cc.sink.audio.muted ? cc.sink.audio.volume : 0
                    onMoved: v => { cc.sink.audio.muted = false; cc.sink.audio.volume = v; }
                    onIconClicked: cc.sink.audio.muted = !cc.sink.audio.muted
                }
            }

            // Sound: devices + per-app volume (expanded)
            Column {
                visible: cc.soundExpanded
                width: parent.width
                spacing: 2
                Repeater {
                    model: [{ title: "Output", list: cc.outputs, current: Pipewire.defaultAudioSink, set: n => Pipewire.preferredDefaultAudioSink = n },
                            { title: "Input", list: cc.inputs, current: Pipewire.defaultAudioSource, set: n => Pipewire.preferredDefaultAudioSource = n }]
                    Column {
                        required property var modelData
                        width: parent.width
                        visible: modelData.list.length > 0
                        Text {
                            text: modelData.title
                            color: cc.theme.textDim
                            font { family: cc.theme.font; pixelSize: 11; weight: Font.DemiBold }
                            topPadding: 4; bottomPadding: 2
                        }
                        Repeater {
                            model: parent.modelData.list
                            Rectangle {
                                id: devRow2
                                required property var modelData
                                readonly property var group: parent.modelData
                                readonly property bool isCurrent: group.current === modelData
                                width: parent.width; height: 32; radius: 8
                                color: dh3.hovered ? cc.theme.hover : "transparent"
                                Text {
                                    id: devIco
                                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                                    text: devRow2.isCurrent ? "check" : (devRow2.group.title === "Output" ? "speaker" : "mic")
                                    color: devRow2.isCurrent ? cc.theme.accent : cc.theme.textDim
                                    font { family: cc.theme.iconFont; pixelSize: 16 }
                                }
                                Text {
                                    anchors { left: devIco.right; leftMargin: 8; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    text: cc.nodeName(devRow2.modelData)
                                    elide: Text.ElideRight
                                    color: cc.theme.text
                                    font { family: cc.theme.font; pixelSize: 12; weight: devRow2.isCurrent ? Font.DemiBold : Font.Normal }
                                }
                                HoverHandler { id: dh3 }
                                TapHandler { onTapped: devRow2.group.set(devRow2.modelData) }
                            }
                        }
                    }
                }
                Text {
                    visible: cc.appStreams.length > 0
                    text: "Apps"
                    color: cc.theme.textDim
                    font { family: cc.theme.font; pixelSize: 11; weight: Font.DemiBold }
                    topPadding: 6; bottomPadding: 2
                }
                Repeater {
                    model: cc.appStreams
                    Column {
                        required property var modelData
                        width: parent.width
                        spacing: 3
                        Text {
                            text: cc.streamName(modelData)
                            elide: Text.ElideRight
                            width: parent.width
                            color: cc.theme.text
                            font { family: cc.theme.font; pixelSize: 11 }
                        }
                        Slider {
                            width: parent.width
                            theme: cc.theme
                            icon: modelData.audio && modelData.audio.muted ? "volume_off" : "volume_up"
                            value: modelData.audio && !modelData.audio.muted ? modelData.audio.volume : 0
                            onMoved: v => { modelData.audio.muted = false; modelData.audio.volume = v; }
                            onIconClicked: modelData.audio.muted = !modelData.audio.muted
                        }
                    }
                }
            }

            PowerModeSelector { width: parent.width; theme: cc.theme }

            // Plugin sections
            Repeater {
                model: cc.plugins ? cc.plugins.controlCenterPlugins : []
                PluginSlot {
                    required property var modelData
                    width: parent.width
                    plugin: modelData
                    file: modelData.controlCenter
                    api: cc.pluginApi
                }
            }

            // Now playing
            Rectangle {
                visible: !!cc.player
                width: parent.width
                height: 64
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.07)

                Rectangle {
                    id: art
                    anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                    width: 48; height: 48; radius: 8
                    color: Qt.rgba(1, 1, 1, 0.1)
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: cc.player ? cc.player.trackArtUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(96, 96)
                    }
                }
                Column {
                    anchors { left: art.right; leftMargin: 10; right: controls.left; rightMargin: 6; verticalCenter: parent.verticalCenter }
                    Text {
                        width: parent.width
                        text: cc.player ? (cc.player.trackTitle || cc.player.identity) : ""
                        elide: Text.ElideRight
                        color: cc.theme.text
                        font { family: cc.theme.font; pixelSize: 13; weight: Font.DemiBold }
                    }
                    Text {
                        width: parent.width
                        text: cc.player ? cc.player.trackArtist : ""
                        elide: Text.ElideRight
                        color: cc.theme.textDim
                        font { family: cc.theme.font; pixelSize: 12 }
                    }
                }
                Row {
                    id: controls
                    anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    Repeater {
                        model: [
                            { icon: "skip_previous", run: () => cc.player.previous(), on: cc.player && cc.player.canGoPrevious },
                            { icon: cc.player && cc.player.isPlaying ? "pause" : "play_arrow", run: () => cc.player.togglePlaying(), on: cc.player && cc.player.canTogglePlaying },
                            { icon: "skip_next", run: () => cc.player.next(), on: cc.player && cc.player.canGoNext },
                        ]
                        Text {
                            required property var modelData
                            width: 28
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData.icon
                            opacity: modelData.on ? 1 : 0.35
                            color: cc.theme.text
                            font { family: cc.theme.iconFont; pixelSize: 22 }
                            TapHandler { enabled: !!modelData.on; onTapped: modelData.run() }
                        }
                    }
                }
            }
        }
    }
}
