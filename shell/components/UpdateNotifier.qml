import QtQuick
import Quickshell
import Quickshell.Io

// Checks for app (Flathub) and system (Debian) updates 2 minutes after login
// and every 6 hours; notifies when the count changes.
Scope {
    id: root
    signal openRequested()

    readonly property string helper: Quickshell.shellDir + "/scripts/myshell-apps.py"
    property int lastTotal: 0

    Timer {
        interval: 2 * 60 * 1000
        running: true
        onTriggered: { refresh.running = true; periodic.start(); }
    }
    Timer {
        id: periodic
        interval: 6 * 60 * 60 * 1000
        repeat: true
        onTriggered: refresh.running = true
    }

    // Refresh metadata first (quietly), then count.
    Process {
        id: refresh
        command: ["python3", "-I", root.helper, "refresh"]
        onExited: check.running = true
    }
    Process {
        id: check
        command: ["python3", "-I", root.helper, "updates"]
        stdout: SplitParser {
            onRead: line => {
                let o; try { o = JSON.parse(line); } catch (e) { return; }
                if (o.event !== "updates") return;
                const total = o.flatpak + o.system + (o.firmware || 0);
                if (total > 0 && total !== root.lastTotal) notify.createObject(root, { total }).running = true;
                root.lastTotal = total;
            }
        }
    }
    Component {
        id: notify
        Process {
            id: p
            required property int total
            command: ["notify-send", "-a", "Apps", "-i", "system-software-update",
                      "-A", "default=Open Apps", "-A", "open=Open Apps",
                      total === 1 ? "1 update available" : total + " updates available",
                      "Install them from Apps › Installed."]
            stdout: StdioCollector {
                onStreamFinished: { const a = text.trim(); if (a === "open" || a === "default") root.openRequested(); }
            }
            onExited: destroy()
        }
    }
}
