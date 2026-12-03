import QtQuick
import Quickshell.Io

// CPU and memory use, refreshed every 2 seconds.
Item {
    id: root
    property var api
    property var theme
    property var manifest

    property real cpu: 0
    property real mem: 0
    property var last: null          // previous /proc/stat totals

    implicitWidth: row.implicitWidth + 16
    implicitHeight: 24

    Process {
        id: sample
        command: ["sh", "-c", "head -1 /proc/stat; grep -E '^(MemTotal|MemAvailable):' /proc/meminfo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                const t = lines[0].split(/\s+/).slice(1).map(Number);
                const idle = t[3] + (t[4] || 0), total = t.reduce((a, b) => a + b, 0);
                if (root.last) {
                    const dt = total - root.last.total, di = idle - root.last.idle;
                    root.cpu = dt > 0 ? (1 - di / dt) : 0;
                }
                root.last = { total, idle };
                const kb = k => Number((lines.find(l => l.startsWith(k)) || "0 0").split(/\s+/)[1]);
                root.mem = 1 - kb("MemAvailable") / Math.max(1, kb("MemTotal"));
            }
        }
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: sample.running = true }

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: root.theme.hover
        opacity: mouse.containsMouse ? 1 : 0
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 10
        Repeater {
            model: [{ icon: "memory", value: root.cpu }, { icon: "storage", value: root.mem }]
            Row {
                required property var modelData
                spacing: 4
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: modelData.icon
                    color: modelData.value > 0.85 ? "#f2788e" : root.theme.textDim
                    font { family: root.theme.iconFont; pixelSize: 14 }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    text: Math.round(modelData.value * 100) + "%"
                    color: root.theme.text
                    font { family: root.theme.font; pixelSize: 12; weight: Font.Medium; features: { "tnum": 1 } }
                }
            }
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.api.run(["flatpak", "run", "io.missioncenter.MissionCenter"])
    }
}
