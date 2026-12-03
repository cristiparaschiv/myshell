import QtQuick
import Quickshell
import Quickshell.Io

// Quick tools for the control center: Keep Awake, screen recording, colour
// picker, copy text from screen (OCR), screenshot.
Scope {
    id: root

    property bool keepAwake: false               // the bar holds the idle inhibitor

    // ---- screen recording (wf-recorder, primary screen, no audio) ---------
    readonly property bool recording: recorder.running
    property date recordingStart: new Date()
    property string recordingFile: ""
    readonly property string videosDir: Quickshell.env("HOME") + "/Videos/Recordings"

    function toggleRecording() {
        if (recorder.running) { recorder.signal(2); return; }          // SIGINT: finish the file
        const name = "Recording " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH-mm-ss") + ".mp4";
        recordingFile = videosDir + "/" + name;
        recorder.command = ["sh", "-c", "mkdir -p \"$1\" && exec setpriv --pdeathsig INT wf-recorder -y -o \"$2\" -f \"$3\"",
                            "sh", videosDir, Quickshell.screens[0].name, recordingFile];
        recordingStart = new Date();
        recorder.running = true;
    }
    Process {
        id: recorder
        onExited: code => {
            if (!root.recordingFile) return;
            const f = root.recordingFile;
            Quickshell.execDetached(["sh", "-c",
                "[ -s \"$1\" ] || exit 0; a=$(notify-send -a 'Screen Recording' -i media-record -A default=Open -A open=Open -A folder='Show in Folder' " +
                "'Recording saved' \"$(basename \"$1\")\"); case \"$a\" in open|default) xdg-open \"$1\";; folder) xdg-open \"$(dirname \"$1\")\";; esac",
                "sh", f]);
            root.recordingFile = "";
        }
    }

    // ---- colour picker (niri) -------------------------------------------------
    function pickColor() { picker.running = true; }
    Process {
        id: picker
        command: ["niri", "msg", "--json", "pick-color"]
        stdout: StdioCollector {
            onStreamFinished: {
                let c; try { c = JSON.parse(text); } catch (e) { return; }
                if (!c || !c.rgb) return;                                    // cancelled
                const hex = "#" + c.rgb.map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
                Quickshell.execDetached(["wl-copy", hex]);
                Quickshell.execDetached(["notify-send", "-a", "Colour Picker", "-i", "color-select",
                    hex + " copied", "rgb(" + c.rgb.map(v => Math.round(v * 255)).join(", ") + ")"]);
            }
        }
    }

    // ---- copy text from screen: select an area, OCR it, copy -------------------
    function copyText() {
        Quickshell.execDetached(["sh", "-c",
            "g=$(slurp) || exit 0; t=$(grim -g \"$g\" - | tesseract stdin stdout -l eng 2>/dev/null | sed -e 's/[[:space:]]*$//'); " +
            "if [ -n \"$t\" ]; then printf '%s' \"$t\" | wl-copy; notify-send -a 'Copy Text' -i edit-copy 'Text copied' \"$(printf '%s' \"$t\" | head -c 160)\"; " +
            "else notify-send -a 'Copy Text' -i dialog-warning 'No text found' 'Try selecting a larger area.'; fi"]);
    }

    function screenshot() { Quickshell.execDetached(["niri", "msg", "action", "screenshot"]); }
}
