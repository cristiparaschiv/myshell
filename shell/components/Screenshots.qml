import QtQuick
import Quickshell
import Quickshell.Io

// Notifies when niri saves a screenshot (Print / Super+Shift+S), with a
// thumbnail and Open / Show in Folder actions. niri also puts it on the
// clipboard.
Scope {
    id: root
    readonly property string dir: Quickshell.env("HOME") + "/Pictures/Screenshots"

    Process {
        id: watcher
        running: true
        // pdeathsig: no orphaned watchers when the shell restarts.
        command: ["sh", "-c", "mkdir -p \"$1\" && exec setpriv --pdeathsig TERM inotifywait -m -q -e close_write -e moved_to --format '%w%f' \"$1\"", "sh", root.dir]
        stdout: SplitParser {
            onRead: path => { if (/\.(png|jpe?g)$/i.test(path)) root.announce(path); }
        }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 2000; onTriggered: watcher.running = true }

    function announce(path) {
        // notify-send waits for the chosen action and prints it; act on it.
        const n = notifier.createObject(root, { path });
        n.running = true;
    }

    Component {
        id: notifier
        Process {
            id: proc
            required property string path
            command: ["notify-send", "-a", "Screenshot", "-i", "applets-screenshooter",
                      "-h", "string:image-path:" + path, "-t", "8000",
                      "-A", "default=Open", "-A", "open=Open", "-A", "folder=Show in Folder",
                      "Screenshot saved", path.split("/").pop() + " · copied to the clipboard"]
            stdout: StdioCollector {
                onStreamFinished: {
                    const a = text.trim();
                    if (a === "open" || a === "default") Quickshell.execDetached(["xdg-open", proc.path]);
                    else if (a === "folder") Quickshell.execDetached(["xdg-open", root.dir]);
                }
            }
            onExited: destroy()
        }
    }
}
