import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower

// Idle, sleep and battery policy.
//   - lock after `lockAfter` idle seconds, screens off `screenOffDelay` later
//   - screens off after 30 s idle while locked
//   - suspend after `suspendAfter` idle seconds, on battery only
//   - lock before the system sleeps (holds a logind delay inhibitor until
//     the lock is confirmed, so the desktop never shows on resume)
//   - `loginctl lock-session` locks
//   - low battery warnings
// Apps inhibiting idle (video players, presentations) are respected.
Scope {
    id: root

    required property bool locked          // lock screen confirmed up
    // Seconds; 0 = never. Set from Settings.
    property int lockAfter: 300
    property int displayOffAfter: 360
    property int suspendAfter: 900
    signal lockRequested()

    // Virtual machines (e.g. QEMU on Apple Silicon) can often suspend but
    // never wake up again, so sleep is only offered on real hardware.
    property bool canSleep: false
    Process {
        running: true
        command: ["systemd-detect-virt", "--quiet"]
        onExited: code => root.canSleep = code !== 0      // non-zero: not virtualized
    }

    function powerOffMonitors() { Quickshell.execDetached(["niri", "msg", "action", "power-off-monitors"]); }

    // ---- idle -------------------------------------------------------------
    IdleMonitor {
        enabled: root.lockAfter > 0
        timeout: Math.max(1, root.lockAfter)
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) root.lockRequested()
    }
    IdleMonitor {
        enabled: root.displayOffAfter > 0
        timeout: Math.max(1, root.displayOffAfter)
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) root.powerOffMonitors()
    }
    IdleMonitor {
        enabled: root.locked
        timeout: 30
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) root.powerOffMonitors()
    }
    IdleMonitor {
        enabled: UPower.onBattery && root.canSleep && root.suspendAfter > 0
        timeout: Math.max(1, root.suspendAfter)
        respectInhibitors: true
        onIsIdleChanged: if (isIdle) Quickshell.execDetached(["/usr/libexec/myshell/myshell-sleep"])
    }

    // ---- logind: lock before sleep, lock-session ---------------------------
    // Our session's object path: /org/freedesktop/login1/session/<escaped id>
    readonly property string sessionId: Quickshell.env("XDG_SESSION_ID") || ""
    readonly property string sessionPath: {
        if (!sessionId) return "";
        let esc = "";
        for (let i = 0; i < sessionId.length; i++) {
            const c = sessionId[i];
            const plain = /[A-Za-z0-9]/.test(c) && !(i === 0 && /[0-9]/.test(c));
            esc += plain ? c : "_" + c.charCodeAt(0).toString(16).padStart(2, "0");
        }
        return "/org/freedesktop/login1/session/" + esc;
    }

    // Delay inhibitor: logind waits (up to InhibitDelayMaxSec) for us to lock.
    Process {
        id: inhibitor
        running: true
        // pdeathsig: dies with the shell, so restarts never leave a stale inhibitor.
        command: ["setpriv", "--pdeathsig", "TERM", "systemd-inhibit", "--what=sleep", "--mode=delay", "--who=myshell",
                  "--why=Lock the screen before sleeping", "sleep", "infinity"]
    }
    property bool sleeping: false
    onLockedChanged: if (locked && sleeping) inhibitor.running = false   // locked: let sleep proceed

    Process {
        id: watcher
        running: true
        command: ["setpriv", "--pdeathsig", "TERM", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1"]
        stdout: SplitParser {
            onRead: line => {
                if (line.includes("Manager.PrepareForSleep (true")) {
                    root.sleeping = true;
                    if (root.locked) inhibitor.running = false;
                    else root.lockRequested();
                } else if (line.includes("Manager.PrepareForSleep (false")) {
                    root.sleeping = false;
                    inhibitor.running = true;
                } else if (line.includes("Session.Lock ()")
                           && (!root.sessionPath || line.startsWith(root.sessionPath + ":"))) {
                    root.lockRequested();
                }
            }
        }
        onExited: restartWatcher.start()
    }
    Timer { id: restartWatcher; interval: 2000; onTriggered: watcher.running = true }

    // ---- automatic Power Saver -------------------------------------------------
    // Below 20% on battery: switch to Power Saver; back to what it was when
    // plugged in (only if we were the ones who switched).
    property bool autoPowerSaver: true
    property var restoreProfile: null
    function checkPowerSaver() {
        if (!battery || !battery.isLaptopBattery) return;
        if (UPower.onBattery && autoPowerSaver && pct <= 0.2 && PowerProfiles.profile !== PowerProfile.PowerSaver) {
            restoreProfile = PowerProfiles.profile;
            PowerProfiles.profile = PowerProfile.PowerSaver;
            Quickshell.execDetached(["notify-send", "-a", "Power", "-i", "battery-low", "Power Saver on",
                                     "Battery is at " + Math.round(pct * 100) + "%. Saving energy until you plug in."]);
        } else if (!UPower.onBattery && restoreProfile !== null) {
            PowerProfiles.profile = restoreProfile;
            restoreProfile = null;
        }
    }
    Connections {
        target: UPower
        function onOnBatteryChanged() { root.checkPowerSaver(); }
    }

    // ---- battery warnings ---------------------------------------------------
    readonly property var battery: UPower.displayDevice
    readonly property real pct: battery ? (battery.percentage > 1 ? battery.percentage / 100 : battery.percentage) : 1
    property int warnedAt: 100
    onPctChanged: {
        checkPowerSaver();
        if (!battery || !battery.isLaptopBattery) return;
        if (!UPower.onBattery) { warnedAt = 100; return; }
        const p = Math.round(pct * 100);
        for (const level of [5, 10]) {
            if (p <= level && warnedAt > level) {
                warnedAt = level;
                Quickshell.execDetached(["notify-send", "-a", "Power", "-u", "critical", "-i", "battery-caution",
                    "Battery " + p + "%", level === 5 ? "Battery critically low. Connect a charger now."
                                                      : "Connect a charger soon."]);
                break;
            }
        }
    }
}
