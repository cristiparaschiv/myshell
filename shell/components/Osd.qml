import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

// Volume / brightness / media keys. niri routes the keys here over IPC
// (`quickshell ipc ... call osd <fn>`); we apply the change and show a
// short macOS-style indicator at the bottom centre.
Scope {
    id: root
    property var theme

    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: root.sink ? [root.sink] : [] }

    property string icon: "volume_up"
    property real value: 0
    property string text: ""             // text mode (no bar), e.g. the keyboard layout
    property bool shown: false
    Timer { id: hideTimer; interval: 1400; onTriggered: root.shown = false }
    function showText(ic, t) {
        icon = ic;
        text = t;
        shown = true;
        hideTimer.restart();
    }
    function show(ic, v) {
        text = "";
        icon = ic;
        value = Math.max(0, Math.min(1, v));
        shown = true;
        hideTimer.restart();
    }

    function volumeIcon() {
        const a = sink && sink.audio;
        if (!a || a.muted || a.volume === 0) return "volume_off";
        return a.volume < 0.34 ? "volume_mute" : a.volume < 0.67 ? "volume_down" : "volume_up";
    }
    function changeVolume(delta) {
        const a = sink && sink.audio;
        if (!a) return;
        a.muted = false;
        a.volume = Math.max(0, Math.min(1, Math.round((a.volume + delta) * 100) / 100));
        show(volumeIcon(), a.volume);
    }

    // Brightness via brightnessctl; -m prints the new state: name,class,cur,pct,max
    Process {
        id: bright
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(",");
                if (f.length >= 5) root.show("light_mode", parseInt(f[2]) / parseInt(f[4]));
            }
        }
    }
    function changeBrightness(step) {
        bright.command = ["brightnessctl", "-m", "-c", "backlight", "set", step];
        bright.running = true;
    }

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values[0] || null

    IpcHandler {
        target: "osd"
        function volumeUp(): void { root.changeVolume(0.05); }
        function volumeDown(): void { root.changeVolume(-0.05); }
        function volumeMute(): void {
            const a = root.sink && root.sink.audio;
            if (!a) return;
            a.muted = !a.muted;
            root.show(root.volumeIcon(), a.muted ? 0 : a.volume);
        }
        function micMute(): void {
            const src = Pipewire.defaultAudioSource;
            if (src && src.audio) {
                src.audio.muted = !src.audio.muted;
                root.show(src.audio.muted ? "mic_off" : "mic", src.audio.muted ? 0 : src.audio.volume);
            }
        }
        function brightnessUp(): void { root.changeBrightness("+5%"); }
        function brightnessDown(): void { root.changeBrightness("5%-"); }
        function playPause(): void { if (root.player) root.player.togglePlaying(); }
        function next(): void { if (root.player) root.player.next(); }
        function previous(): void { if (root.player) root.player.previous(); }
        function stop(): void { if (root.player) root.player.stop(); }
    }
    PwObjectTracker { objects: Pipewire.defaultAudioSource ? [Pipewire.defaultAudioSource] : [] }

    PanelWindow {
        screen: Quickshell.screens[0]
        visible: root.shown || card.opacity > 0
        anchors.bottom: true
        margins.bottom: 170
        implicitWidth: root.text ? Math.max(260, osdText.implicitWidth + 80) : 260
        implicitHeight: 52
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "myshell-osd"
        mask: Region {}                                  // never takes input

        BackgroundEffect.blurRegion: Region { item: card; radius: 26 }

        Rectangle {
            id: card
            anchors.fill: parent
            radius: 26
            color: root.theme.glassSolid
            border.color: root.theme.glassBorder
            border.width: 1
            opacity: root.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            Text {
                id: glyph
                anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
                text: root.icon
                color: root.theme.text
                font { family: root.theme.iconFont; pixelSize: 22 }
            }
            Text {
                id: osdText
                visible: root.text !== ""
                anchors { left: glyph.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                text: root.text
                color: root.theme.text
                font { family: root.theme.font; pixelSize: 15; weight: Font.Medium }
            }
            Rectangle {
                visible: root.text === ""
                anchors { left: glyph.right; leftMargin: 12; right: parent.right; rightMargin: 20; verticalCenter: parent.verticalCenter }
                height: 6
                radius: 3
                color: Qt.rgba(1, 1, 1, 0.18)
                Rectangle {
                    width: parent.width * root.value
                    height: parent.height
                    radius: 3
                    color: root.theme.text
                    Behavior on width { NumberAnimation { duration: 90 } }
                }
            }
        }
    }
}
