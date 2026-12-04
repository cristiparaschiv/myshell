import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower

// macOS-style top bar.
//   left:   system menu, focused app name (app menu)
//   center: niri workspaces of this output
//   right:  tray, volume, battery, date/time
PanelWindow {
    id: bar

    required property var modelData       // ShellScreen
    required property var niri            // NiriService
    property var notifications            // Notifications
    property bool canSleep: false          // Power.canSleep
    property var layoutCodes: []           // Settings: keyboardLayouts (["us", "ro"])
    property var weather                   // Weather
    property var tools                     // Tools
    property var nightLight                // Settings (nightLight flag)
    property var plugins                   // PluginManager
    property var pluginApi
    signal locationRequested()
    signal connectRequested()
    signal shortcutsRequested()
    signal keyboardSettingsRequested()
    signal powerSettingsRequested()
    signal settingsRequested()
    property var theme: Theme {}
    signal lockRequested()

    screen: modelData
    anchors { top: true; left: true; right: true }
    implicitHeight: theme.barHeight
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: theme.barHeight          // reserve the bar's height for tiling
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "myshell-bar"

    BackgroundEffect.blurRegion: Region { item: bg }

    readonly property var focused: niri.focusedWindow
    readonly property var focusedEntry: focused ? (DesktopEntries.applications.values, niri.entryForWindow(focused)) : null
    readonly property string appName: focused ? (focusedEntry ? focusedEntry.name : (focused.app_id || "Window")) : "Desktop"

    Rectangle {
        id: bg
        anchors.fill: parent
        color: bar.theme.glass
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.06) }
    }

    // ---- left -----------------------------------------------------------
    Row {
        anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
        spacing: 2

        BarButton {
            id: logo
            theme: bar.theme
            icon: "blur_on"
            iconSize: 18
            onClicked: systemMenu.open(logo)
        }
        BarButton {
            id: appButton
            theme: bar.theme
            label: bar.appName
            bold: true
            onClicked: if (bar.focused) appMenu.open(appButton)
        }
    }

    Menu {
        id: systemMenu
        theme: bar.theme
        anchor.window: bar
        items: [
            { text: "System Settings…", action: () => bar.settingsRequested() },
            { text: "Apps…", action: () => Quickshell.execDetached(["quickshell", "ipc", "-p", Quickshell.shellDir + "/shell.qml", "call", "apps", "open"]) },
            { text: "Connect to Server…", action: () => bar.connectRequested() },
            { text: "Keyboard Shortcuts…", action: () => bar.shortcutsRequested() },
            { separator: true },
            { text: "Lock Screen", action: () => bar.lockRequested() },
            { separator: true },
        ].concat(bar.canSleep ? [
            { text: "Sleep", action: () => Quickshell.execDetached(["/usr/libexec/myshell/myshell-sleep"]) },
        ] : []).concat([
            { text: "Restart…", action: () => Quickshell.execDetached(["systemctl", "reboot"]) },
            { text: "Shut Down…", action: () => Quickshell.execDetached(["systemctl", "poweroff"]) },
            { separator: true },
            { text: "Log Out", action: () => bar.niri.quit() },
        ])
    }

    Menu {
        id: layoutMenu
        theme: bar.theme
        anchor.window: bar
        menuWidth: 260
    }

    Menu {
        id: appMenu
        theme: bar.theme
        anchor.window: bar
        items: bar.focused ? [
            { text: bar.focused.is_floating ? "Tile Window" : "Float Window", action: () => bar.niri.toggleFloating(bar.focused.id) },
            { separator: true },
            { text: "Close Window", action: () => bar.niri.closeWindow(bar.focused.id) },
        ] : []
    }

    // ---- center: workspaces ---------------------------------------------
    Row {
        anchors.centerIn: parent
        spacing: 6

        Repeater {
            model: bar.niri.workspacesOn(bar.modelData.name)

            Rectangle {
                required property var modelData
                readonly property bool occupied: bar.niri.windows.some(w => w.workspace_id === modelData.id)
                height: 7
                width: modelData.is_active ? 22 : 7
                radius: height / 2
                anchors.verticalCenter: parent.verticalCenter
                color: modelData.is_urgent ? "#ff9b9b" : bar.theme.text
                opacity: modelData.is_active ? 0.95 : (occupied ? 0.55 : 0.22)
                Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 220 } }

                TapHandler {
                    margin: 6
                    onTapped: bar.niri.focusWorkspace(modelData.idx)
                }
            }
        }
    }

    // ---- right ------------------------------------------------------------
    Row {
        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 4

        // Privacy: orange dot while something records the mic, camera or screen.
        Rectangle {
            id: privacy
            readonly property var recorders: Pipewire.nodes.values.filter(n => (n.type & PwNodeType.Stream) && (n.type & PwNodeType.Source))
            readonly property bool mic: recorders.some(n => n.type & PwNodeType.Audio)
            readonly property bool video: recorders.some(n => n.type & PwNodeType.Video)
            visible: mic || video
            anchors.verticalCenter: parent.verticalCenter
            width: privacyRow.implicitWidth + 14; height: 22; radius: 11
            color: Qt.rgba(1, 0.62, 0.25, 0.20)
            Row {
                id: privacyRow
                anchors.centerIn: parent
                spacing: 4
                Text { visible: privacy.mic; text: "mic"; color: "#ffa04a"; font { family: bar.theme.iconFont; pixelSize: 14 } }
                Text { visible: privacy.video; text: "videocam"; color: "#ffa04a"; font { family: bar.theme.iconFont; pixelSize: 14 } }
            }
        }

        // Tray
        Repeater {
            model: SystemTray.items
            Item {
                id: trayItem
                required property var modelData
                width: 26; height: bar.theme.barHeight
                IconImage {
                    anchors.centerIn: parent
                    implicitSize: 16
                    source: trayItem.modelData.icon
                }
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        const m = trayItem.modelData;
                        if (mouse.button === Qt.RightButton || m.onlyMenu) {
                            if (m.hasMenu) {
                                const p = trayItem.mapToItem(null, 0, trayItem.height);
                                m.display(bar, p.x, p.y);
                            }
                        } else {
                            m.activate();
                        }
                    }
                    onWheel: wheel => trayItem.modelData.scroll(wheel.angleDelta.y, false)
                }
            }
        }

        // Keyboard layout (only with more than one): click for the list.
        BarButton {
            id: layoutButton
            visible: bar.niri.keyboardLayouts.length > 1
            theme: bar.theme
            label: (bar.layoutCodes[bar.niri.keyboardLayoutIndex] || "").split(":")[0].toUpperCase()
            bold: true
            onClicked: {
                layoutMenu.items = bar.niri.keyboardLayouts.map((name, i) => ({
                    text: (i === bar.niri.keyboardLayoutIndex ? "✓  " : "     ") + name,
                    action: () => bar.niri.setKeyboardLayout(i) }))
                    .concat([{ separator: true }, { text: "Keyboard Settings…", action: () => bar.keyboardSettingsRequested() }]);
                layoutMenu.open(layoutButton);
            }
        }

        // Volume (hidden without a PipeWire sink)
        PwObjectTracker { objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : [] }
        BarButton {
            id: volume
            readonly property var sink: Pipewire.defaultAudioSink
            readonly property real vol: sink && sink.audio ? sink.audio.volume : 0
            readonly property bool muted: sink && sink.audio ? sink.audio.muted : false
            visible: !!(sink && sink.audio)
            theme: bar.theme
            icon: muted || vol === 0 ? "volume_off" : vol < 0.34 ? "volume_mute" : vol < 0.67 ? "volume_down" : "volume_up"
            label: volume.hovered ? (muted ? "Muted" : Math.round(vol * 100) + "%") : ""
            onClicked: sink.audio.muted = !muted
            onScrolled: delta => sink.audio.volume = Math.max(0, Math.min(1, vol + (delta > 0 ? 0.05 : -0.05)))
        }

        // Battery (laptops): state icon + percentage; amber in Power Saver.
        BarButton {
            id: batteryButton
            readonly property var dev: UPower.displayDevice
            readonly property real pct: dev ? (dev.percentage > 1 ? dev.percentage / 100 : dev.percentage) : 0
            readonly property bool charging: !!dev && (dev.state === UPowerDeviceState.Charging || dev.state === UPowerDeviceState.FullyCharged
                                                      || dev.state === UPowerDeviceState.PendingCharge)
            visible: !!(dev && dev.isLaptopBattery)
            theme: bar.theme
            icon: !UPower.onBattery ? (dev && dev.state === UPowerDeviceState.FullyCharged ? "power" : "battery_charging_full")
                : pct > 0.9 ? "battery_full" : pct > 0.7 ? "battery_6_bar" : pct > 0.5 ? "battery_5_bar"
                : pct > 0.3 ? "battery_3_bar" : pct > 0.15 ? "battery_2_bar" : "battery_alert"
            label: Math.round(pct * 100) + "%"
            onClicked: batteryPanel.toggle(batteryButton)
            Rectangle {                     // Power Saver tint, like macOS Low Power Mode
                anchors.fill: parent; radius: 6
                visible: PowerProfiles.profile === PowerProfile.PowerSaver
                color: Qt.rgba(0.94, 0.81, 0.54, 0.18)
            }
            Rectangle {                     // low battery tint
                anchors.fill: parent; radius: 6
                visible: UPower.onBattery && batteryButton.pct <= 0.15
                color: Qt.rgba(0.95, 0.47, 0.55, 0.22)
            }
        }
        // Recording indicator: red dot + elapsed time; click to stop.
        BarButton {
            id: recButton
            visible: !!bar.tools && bar.tools.recording
            theme: bar.theme
            icon: "fiber_manual_record"
            iconSize: 14
            SystemClock { id: recClock; precision: SystemClock.Seconds; enabled: recButton.visible }
            label: {
                if (!visible) return "";
                const s = Math.max(0, Math.floor((recClock.date - bar.tools.recordingStart) / 1000));
                return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
            }
            onClicked: bar.tools.toggleRecording()
            Rectangle {                                // tint the glyph red
                anchors.fill: parent; radius: 6
                color: Qt.rgba(1, 0.3, 0.35, 0.22)
            }
        }

        // Plugin widgets
        Repeater {
            model: bar.plugins ? bar.plugins.barPlugins : []
            PluginSlot {
                required property var modelData
                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                plugin: modelData
                file: modelData.bar
                api: bar.pluginApi
            }
        }

        // Weather
        BarButton {
            id: weatherButton
            visible: !!bar.weather
            theme: bar.theme
            readonly property var cur: bar.weather ? bar.weather.current : null
            icon: cur ? bar.weather.describe(cur.code, cur.isDay).glyph : "cloud"
            iconSize: 17
            label: cur ? cur.temp + "°" : ""
            onClicked: weatherPanel.toggle(weatherButton)
        }

        // Control center
        BarButton {
            id: ccButton
            theme: bar.theme
            icon: bar.notifications && bar.notifications.dnd ? "do_not_disturb_on" : "toggle_on"
            iconSize: 18
            onClicked: controlCenter.toggle(ccButton)
        }

        // Date + time -> notification center (dot when there are notifications)
        SystemClock { id: clock; precision: SystemClock.Minutes }
        BarButton {
            id: clockButton
            theme: bar.theme
            label: Qt.formatDateTime(clock.date, "ddd d MMM   HH:mm")
            onClicked: notificationCenter.toggle(clockButton)
            Rectangle {
                visible: !!(bar.notifications && bar.notifications.history.length > 0)
                width: 6; height: 6; radius: 3
                color: bar.theme.accent
                anchors { right: parent.right; top: parent.top; rightMargin: 2; topMargin: 2 }
            }
        }
    }

    // Keep Awake: an idle inhibitor on the primary bar's surface.
    IdleInhibitor {
        window: bar
        enabled: !!bar.tools && bar.tools.keepAwake && bar.modelData === Quickshell.screens[0]
    }

    ControlCenter {
        id: controlCenter
        theme: bar.theme
        notifications: bar.notifications
        tools: bar.tools
        settings: bar.nightLight
        plugins: bar.plugins
        pluginApi: bar.pluginApi
        anchor.window: bar
    }

    BatteryPanel {
        id: batteryPanel
        theme: bar.theme
        settings: bar.nightLight
        anchor.window: bar
        onSettingsRequested: bar.powerSettingsRequested()
    }

    WeatherPanel {
        id: weatherPanel
        theme: bar.theme
        weather: bar.weather
        anchor.window: bar
        onLocationRequested: bar.locationRequested()
    }

    NotificationCenter {
        id: notificationCenter
        theme: bar.theme
        service: bar.notifications
        anchor.window: bar
    }
}
