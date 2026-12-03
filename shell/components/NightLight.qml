import QtQuick
import Quickshell
import Quickshell.Io

// Night Light: warmer colours from sunset to sunrise (wlsunset computes the
// sun position from the location; without one, 20:00 -> 07:00).
// Needs a GPU/driver with gamma control (not available in most VMs).
Scope {
    id: root

    required property var settings
    required property var weather
    readonly property bool enabled: settings.nightLight
    readonly property var command: {
        const c = ["setpriv", "--pdeathsig", "TERM", "wlsunset", "-T", "6500", "-t", String(settings.nightLightTemp)];
        return weather.hasLocation
            ? c.concat(["-l", settings.latitude.toFixed(3), "-L", settings.longitude.toFixed(3)])
            : c.concat(["-S", "07:00", "-s", "20:00"]);
    }
    // Is it night right now (for the control-center subtitle)?
    readonly property bool isNight: {
        clock.date;                                 // re-evaluate every minute
        const now = new Date();
        return now < weather.sunrise || now > weather.sunset;
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }

    Process {
        id: proc
        command: root.command
        running: root.enabled
        // Exited on its own (e.g. no gamma support): retry later, not in a loop.
        onExited: if (root.enabled && !restart.running) retry.start()
    }
    // Parameters changed: restart with the new command.
    onCommandChanged: if (proc.running) { proc.running = false; retry.stop(); restart.start(); }
    Timer { id: restart; interval: 400; onTriggered: proc.running = root.enabled }
    Timer { id: retry; interval: 30000; onTriggered: proc.running = root.enabled }
}
