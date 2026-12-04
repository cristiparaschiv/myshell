//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Services.UPower
import "components"

// Session shell: wallpaper + lock screen.
//
// Boot path: greetd auto-logs in the primary user and the session starts
// LOCKED. The lock screen looks exactly like the greeter; unlocking morphs the
// wallpaper in place and drops the lock, revealing the identical wallpaper
// underneath. One process, so no handoff gap.
//
// Greeter path: the greeter sets MYSHELL_UNLOCKED=1 because it already
// authenticated. Anything else (including a missing variable) starts locked.
ShellRoot {
    id: root
    Component.onCompleted: {
        // The first record comes from the same input as the lock's initial
        // state (how the session started), NOT from lock.locked: when this
        // runs, the lock object's binding may not be applied yet, and writing
        // "unlocked" for a locked session would let a crash skip the password.
        lockStateFile.setText(cameFromGreeter ? "unlocked\n" : "locked\n");
        // Keep per-user app config (Thunar actions/shortcuts) in line with the shell's defaults.
        Quickshell.execDetached(["python3", "-I", Quickshell.shellDir + "/scripts/sync-user-config.py"]);
    }

    // Crash recovery: the supervisor (scripts/myshell-session.sh) restarts the
    // shell in this state; anything but "unlocked" restarts locked. Written
    // synchronously, so it's on disk before the lock state is visible.
    FileView {
        id: lockStateFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/myshell/lockstate"
        blockWrites: true
        printErrors: false
    }
    function recordLockState() { lockStateFile.setText(lock.locked ? "locked\n" : "unlocked\n"); }
    // Every later change, whatever causes it.
    readonly property bool sessionLocked: lock.locked
    onSessionLockedChanged: recordLockState()

    readonly property bool cameFromGreeter: Quickshell.env("MYSHELL_UNLOCKED") === "1"
    readonly property string userName: Quickshell.env("USER") || ""
    readonly property int unlockDuration: 1800

    Accounts { id: accounts }
    readonly property var me: accounts.find(userName) || { name: userName, realName: userName }

    // ---- wallpaper timeline ----------------------------------------------
    // The desktop shows ONE still frame: `sessionTime`. The lock screen's
    // wallpaper starts from that frame and flows on (lockBaseTime/Epoch);
    // unlocking computes the frame the flow will reach when the animation
    // ends, clamps the lock clock there, and makes it the new desktop frame.
    // Both surfaces then render identical inputs: no seam on lock or unlock.
    property real sessionTime: (Date.now() % 86400000) / 1000
    property real lockBaseTime: sessionTime
    property real lockBaseEpoch: Date.now()
    property real lockEndTime: -1

    function lockClockAt(epochMs) {
        return lockBaseTime + (epochMs - lockBaseEpoch) / 1000;
    }

    // ---- keyring ----------------------------------------------------------
    // Greeter logins unlock gnome-keyring through PAM. The autologin path has
    // no password at login, so the first lock-screen unlock hands the password
    // to a fresh, unlocked keyring daemon (replacing the locked one).
    property bool keyringUnlocked: cameFromGreeter
    Process {
        id: keyring
        command: ["gnome-keyring-daemon", "--replace", "--unlock", "--daemonize", "--components=secrets,pkcs11"]
        stdinEnabled: true
        onStarted: {
            write(root.keyringSecret);
            root.keyringSecret = "";
            stdinEnabled = false;          // EOF: the daemon reads the password until here
        }
        onExited: code => root.keyringUnlocked = code === 0
    }
    property string keyringSecret: ""
    function unlockKeyring(password) {
        if (keyringUnlocked || keyring.running) return;
        keyringSecret = password;
        keyring.stdinEnabled = true;
        keyring.running = true;
    }

    // ---- boot reveal ------------------------------------------------------
    // At boot the splash fades to black before niri takes over; the lock
    // screen then fades in from black, so the handover is invisible.
    property real bootReveal: cameFromGreeter ? 1 : 0
    SequentialAnimation {
        running: !root.cameFromGreeter
        PauseAnimation { duration: 250 }
        NumberAnimation { target: root; property: "bootReveal"; to: 1; duration: 1100; easing.type: Easing.OutCubic }
    }

    // ---- lock state -------------------------------------------------------
    property real lockProgress: 0      // lock wallpaper: 0 locked look -> 1 session look
    property bool busy: false
    property bool unlocking: false
    property string errorText: ""
    property string pendingPassword: ""
    signal failed()

    function lockNow() {
        if (lock.locked) return;
        unlockAnim.stop();
        unlocking = false;
        busy = false;
        errorText = "";
        // Start the lock's flow from exactly the frame the desktop shows.
        lockBaseTime = sessionTime;
        lockBaseEpoch = Date.now();
        lockEndTime = -1;
        lockProgress = 1;
        lock.locked = true;
        recordLockState();
        lockAnim.restart();            // reverse wave: session look -> lock look
    }

    function submit(password) {
        if (busy || unlocking) return;
        busy = true;
        errorText = "";
        pendingPassword = password;
        pam.start();
    }

    PamContext {
        id: pam
        config: "myshell-lock"
        user: root.userName
        onPamMessage: {
            if (responseRequired) respond(root.pendingPassword);
        }
        onCompleted: result => {
            root.busy = false;
            const password = root.pendingPassword;
            root.pendingPassword = "";
            if (result === PamResult.Success) {
                root.unlockKeyring(password);
                root.unlocking = true;
                // Frame the lock's flow reaches when the animation ends. The
                // lock clock stops there; the hidden desktop wallpaper renders
                // it now (niri refreshes hidden surfaces ~1/s, well within the
                // animation), so at reveal both show the same pixels.
                const end = root.lockClockAt(Date.now() + root.unlockDuration);
                root.lockEndTime = end;
                root.sessionTime = end;
                unlockAnim.restart();
            } else {
                root.errorText = result === PamResult.MaxTries ? "Too many attempts" : "Wrong password";
                root.failed();
            }
        }
        onError: error => {
            root.busy = false;
            root.pendingPassword = "";
            root.errorText = "Authentication error";
            root.failed();
        }
    }

    NumberAnimation {
        id: lockAnim
        target: root; property: "lockProgress"; to: 0
        duration: 1200; easing.type: Easing.InOutCubic
    }

    SequentialAnimation {
        id: unlockAnim
        NumberAnimation { target: root; property: "lockProgress"; to: 1; duration: root.unlockDuration; easing.type: Easing.InOutCubic }
        // Hold the final frame long enough for it to actually be presented
        // before the lock surface goes away.
        PauseAnimation { duration: 120 }
        ScriptAction {
            script: {
                lock.locked = false;
                root.recordLockState();
                root.unlocking = false;
            }
        }
    }

    // Lock from keybinds: `quickshell ipc -p <shell.qml> call lock lock`
    IpcHandler {
        target: "lock"
        function lock(): void { root.lockNow(); }
        // For tools that restart the shell: never restart a locked session unlocked.
        function isLocked(): bool { return lock.locked; }
    }

    // ---- wallpaper (below everything) ----------------------------------
    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "black"
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "myshell-wallpaper"

            Wallpaper {
                id: wp
                anchors.fill: parent
                progress: 1
                palette: root.wallpaperPalette
                seed: settingsService.seed
                // Still frame: rendered once per change, no continuous redraw.
                live: false
                baseTime: root.sessionTime
                // After the greeter (which ended on black): fade in from black.
                // Under the boot lock: already in place, the lock hides it.
                opacity: root.cameFromGreeter ? 0 : 1
                Timer { interval: 120; running: root.cameFromGreeter; onTriggered: wp.opacity = 1 }
                Behavior on opacity { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
            }
        }
    }

    // ---- top bar + dock ---------------------------------------------------
    Settings { id: settingsService }
    Weather { id: weatherService; settings: settingsService }
    NightLight { settings: settingsService; weather: weatherService }

    // ---- plugins (see plugins/README.md) -----------------------------------
    QtObject {
        id: pluginApiObject
        readonly property var theme: shellTheme
        readonly property var settings: settingsService
        readonly property var weather: weatherService
        readonly property var notifications: notificationService
        function notify(title, body, icon) {
            Quickshell.execDetached(["notify-send", "-a", "Plugin", "-i", icon || "dialog-information", title, body || ""]);
        }
        function run(cmd) { Quickshell.execDetached(cmd); }
        function openUrl(u) { Quickshell.execDetached(["xdg-open", u]); }
        function dataDir(id) { return Quickshell.env("HOME") + "/.local/share/myshell/plugin-data/" + id; }
    }
    PluginManager { id: pluginManager; settings: settingsService; api: pluginApiObject }
    Tools { id: toolsService }
    // quickshell ipc -p <shell.qml> call tools record|pickColor|copyText|keepAwake
    IpcHandler {
        target: "tools"
        function record(): void { toolsService.toggleRecording(); }
        function pickColor(): void { toolsService.pickColor(); }
        function copyText(): void { toolsService.copyText(); }
        function keepAwake(): void { toolsService.keepAwake = !toolsService.keepAwake; }
    }

    // Wallpaper palette, optionally following the sun (re-evaluated every 5 min;
    // the desktop wallpaper is a still frame, so this is one redraw each time).
    property date todNow: new Date()
    Timer { interval: 5 * 60 * 1000; running: true; repeat: true; onTriggered: root.todNow = new Date() }
    readonly property var wallpaperPalette: settingsService.timeOfDay
        ? Palettes.atTime(settingsService.paletteColors, todNow, weatherService.sunrise, weatherService.sunset)
        : settingsService.paletteColors
    NiriService { id: niriService }
    Theme { id: shellTheme; accent: settingsService.accent; font: settingsService.uiFont }

    Notifications { id: notificationService }

    Variants {
        model: Quickshell.screens
        Bar {
            niri: niriService
            theme: shellTheme
            notifications: notificationService
            canSleep: power.canSleep
            layoutCodes: settingsService.keyboardLayouts
            weather: weatherService
            tools: toolsService
            plugins: pluginManager
            pluginApi: pluginApiObject
            nightLight: settingsService
            onLocationRequested: settingsWindow.show("Location & Weather")
            onConnectRequested: connectServer.show("")
            onShortcutsRequested: shortcuts.show()
            onKeyboardSettingsRequested: settingsWindow.show("Keyboard & Mouse")
            onPowerSettingsRequested: settingsWindow.show("Power & Lock")
            onLockRequested: root.lockNow()
            onSettingsRequested: settingsWindow.show()
        }
    }

    Variants {
        model: Quickshell.screens
        Dock {
            niri: niriService
            theme: shellTheme
            baseSize: settingsService.dockSize
            magnify: settingsService.dockMagnify
            behavior: settingsService.dockBehavior
            onLauncherRequested: launcher.toggle()
        }
    }

    PolkitDialog { theme: shellTheme }
    ShortcutsWindow { id: shortcuts; theme: shellTheme }
    QuickLook { theme: shellTheme }
    ConnectServer { id: connectServer; theme: shellTheme; settings: settingsService }
    Clipboard { theme: shellTheme }
    Screenshots {}
    Osd { id: osd; theme: shellTheme }
    Connections {
        target: niriService
        function onKeyboardLayoutSwitched(name) { if (name) osd.showText("keyboard", name); }
    }
    Power {
        id: power
        locked: lock.locked && lock.secure
        lockAfter: settingsService.lockAfterMin * 60
        displayOffAfter: settingsService.displayOffAfterMin * 60
        suspendAfter: settingsService.suspendAfterMin * 60
        autoPowerSaver: settingsService.autoPowerSaver
        onLockRequested: root.lockNow()
    }

    NotificationPopups {
        service: notificationService
        theme: shellTheme
    }

    Launcher {
        id: launcher
        theme: shellTheme
        commands: [
            { name: "Lock Screen", keywords: "lock away", icon: "lock", run: () => root.lockNow() },
            { name: "Log Out", danger: true, keywords: "logout sign out exit", icon: "logout", run: () => niriService.quit() },
            { name: "Restart", danger: true, keywords: "reboot", icon: "restart_alt", run: () => Quickshell.execDetached(["systemctl", "reboot"]) },
            { name: "Shut Down", danger: true, keywords: "power off poweroff halt", icon: "power_settings_new", run: () => Quickshell.execDetached(["systemctl", "poweroff"]) },
        ].concat(power.canSleep ? [{ name: "Sleep", keywords: "suspend", icon: "bedtime", run: () => Quickshell.execDetached(["/usr/libexec/myshell/myshell-sleep"]) }] : [])
        .concat([
            { name: "Night Light", keywords: "night shift warm blue light", icon: "nights_stay", state: settingsService.nightLight ? "On" : "Off",
              hint: "Toggle", run: () => settingsService.nightLight = !settingsService.nightLight },
            { name: "Do Not Disturb", keywords: "dnd focus quiet notifications", icon: "do_not_disturb_on", state: notificationService.dnd ? "On" : "Off",
              hint: "Toggle", run: () => notificationService.dnd = !notificationService.dnd },
            { name: "Keep Awake", keywords: "caffeine coffee inhibit", icon: "coffee", state: toolsService.keepAwake ? "On" : "Off",
              hint: "Toggle", run: () => toolsService.keepAwake = !toolsService.keepAwake },
            { name: "Power Saver", keywords: "power mode battery low eco", icon: "eco", hint: "Power mode", run: () => PowerProfiles.profile = PowerProfile.PowerSaver },
            { name: "Balanced", keywords: "power mode", icon: "balance", hint: "Power mode", run: () => PowerProfiles.profile = PowerProfile.Balanced },
            { name: "Performance", keywords: "power mode fast", icon: "bolt", hint: "Power mode", run: () => PowerProfiles.profile = PowerProfile.Performance },
            { name: "Record Screen", keywords: "recording video capture", icon: "videocam", state: toolsService.recording ? "Recording" : "",
              run: () => toolsService.toggleRecording() },
            { name: "Screenshot", keywords: "capture print", icon: "screenshot_monitor", run: () => toolsService.screenshot() },
            { name: "Pick Colour", keywords: "color picker eyedropper", icon: "colorize", run: () => toolsService.pickColor() },
            { name: "Copy Text from Screen", keywords: "ocr text recognize", icon: "text_fields", run: () => toolsService.copyText() },
            { name: "Clipboard History", keywords: "paste copy", icon: "content_paste", run: () => Quickshell.execDetached(["quickshell", "ipc", "-p", Quickshell.shellDir + "/shell.qml", "call", "clipboard", "toggle"]) },
            { name: "Keyboard Shortcuts", keywords: "keys hotkeys", icon: "keyboard_command_key", run: () => shortcuts.show() },
            { name: "Connect to Server", keywords: "smb sftp network share nas", icon: "dns", run: () => connectServer.show("") },
            { name: "Empty Trash", danger: true, keywords: "trash bin delete", icon: "delete", run: () => Quickshell.execDetached(["gio", "trash", "--empty"]) },
            { name: "Apps", keywords: "store software install", icon: "storefront", run: () => appsWindow.show() },
            { name: "Software Updates", keywords: "update upgrade", icon: "system_update_alt", run: () => appsWindow.show("installed") },
            { name: "Drivers & Add-ons", keywords: "essentials codecs nvidia firmware gaming", icon: "verified_user", run: () => appsWindow.show("essentials") },
            { name: "New Wallpaper Pattern", keywords: "wallpaper background shuffle", icon: "wallpaper",
              run: () => settingsService.seed = Math.round(Math.random() * 1000) / 1000 },
        ])
        .concat(settingsWindow.pages.map(p => ({ name: p.label, keywords: "settings " + p.keywords, icon: "settings", hint: "Settings",
                                                 run: () => settingsWindow.show(p.label) })))
        onConnectRequested: url => connectServer.show(url)
    }

    // First run: the Welcome window, once per account, after the first unlock
    // (and again whenever "Run Setup Again" clears setupDone).
    SetupWindow {
        id: setupWindow
        settings: settingsService
        theme: shellTheme
        userName: root.userName
        realName: root.me.realName || root.userName
    }
    readonly property bool wantSetup: settingsService.loaded && !settingsService.setupDone && !lock.locked
    onWantSetupChanged: if (wantSetup) setupTimer.restart()
    Timer { id: setupTimer; interval: 1200; onTriggered: if (root.wantSetup && !setupWindow.visible) setupWindow.show() }

    SettingsWindow {
        id: settingsWindow
        settings: settingsService
        theme: shellTheme
        canSleep: power.canSleep
        plugins: pluginManager
        onShortcutsRequested: shortcuts.show()
    }
    AppsWindow { id: appsWindow; theme: shellTheme }
    UpdateNotifier { onOpenRequested: appsWindow.show("installed") }
    IpcHandler {
        target: "apps"
        function open(): void { appsWindow.show(); }
        function openPage(page: string): void { appsWindow.show(page); }
        // Install a catalog app by id (scripting / testing): opens the store on it.
        function install(id: string): void {
            const a = appsWindow.app(id);
            if (!a) return;
            appsWindow.show(a.category);
            appsWindow.enqueue("install", a);
        }
    }

    // `quickshell ipc -p <shell.qml> call settings open` (desktop entry, menus)
    IpcHandler {
        target: "settings"
        function open(): void { settingsWindow.show(); }
        // By position in the sidebar (0 = Appearance) …
        function openPage(index: int): void { settingsWindow.show(index); }
        // … or by name: `call settings openNamed Printers`
        function openNamed(name: string): void { settingsWindow.show(name); }
        function pageCount(): int { return settingsWindow.pages.length; }
        // Same three assignments as picking a city in Settings.
        function setLocation(name: string, lat: real, lon: real): void {
            settingsService.locationName = name;
            settingsService.latitude = lat;
            settingsService.longitude = lon;
        }
    }

    // Keybinds: `quickshell ipc -p <shell.qml> call launcher toggle`
    IpcHandler {
        target: "launcher"
        function toggle(): void { launcher.toggle(); }
        // Open with text typed, e.g. ":" for the emoji picker.
        function search(text: string): void { launcher.showWith(text); }
    }

    // ---- lock screen ----------------------------------------------------
    WlSessionLock {
        id: lock
        locked: !root.cameFromGreeter

        WlSessionLockSurface {
            id: surface
            readonly property bool primary: screen && Quickshell.screens.length > 0 && screen.name === Quickshell.screens[0].name
            color: "black"

            Wallpaper {
                anchors.fill: parent
                opacity: root.bootReveal
                palette: root.wallpaperPalette
                seed: settingsService.seed
                progress: root.lockProgress
                baseTime: root.lockBaseTime
                baseEpoch: root.lockBaseEpoch
                endTime: root.lockEndTime
            }

            LoginPanel {
                id: panel
                anchors.fill: parent
                visible: surface.primary
                reveal: root.bootReveal
                userName: root.me.name
                realName: root.me.realName
                busy: root.busy
                unlocking: root.unlocking
                errorText: root.errorText
                showOtherUser: accounts.users.length > 1
                layoutCode: niriService.keyboardLayouts.length > 1
                    ? (settingsService.keyboardLayouts[niriService.keyboardLayoutIndex] || "").split(":")[0].toUpperCase() : ""
                layoutName: niriService.keyboardLayouts.length > 1 ? niriService.keyboardLayoutName : ""
                onLayoutClicked: niriService.nextKeyboardLayout()
                onSubmitted: password => root.submit(password)
                onErrorTextChanged: root.errorText = errorText
                // Ends this session; greetd then shows the full greeter.
                onOtherUserRequested: Quickshell.execDetached(["niri", "msg", "action", "quit", "--skip-confirmation"])
                Component.onCompleted: focusInput()
                Connections { target: root; function onFailed() { panel.fail(); } }
                Connections {
                    target: lock
                    function onLockedChanged() { if (lock.locked) { panel.clear(); panel.focusInput(); } }
                }
            }
        }
    }
}
