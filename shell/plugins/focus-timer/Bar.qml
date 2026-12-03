import QtQuick
import Quickshell.Io
import "Timer.js" as T

// Countdown in the bar while a focus session runs; click to stop.
Item {
    id: root
    property var api
    property var theme
    property var manifest

    property real end: 0
    property string label: ""
    property real now: Date.now()
    readonly property bool running: end > now

    visible: running
    implicitWidth: visible ? row.implicitWidth + 16 : 0
    implicitHeight: 24

    FileView {
        id: state
        path: root.api.dataDir(root.manifest.id) + "/state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { const s = JSON.parse(text()); root.end = s.end; root.label = s.label || "Focus"; } catch (e) {} }
    }
    Timer {
        interval: 1000; running: root.end > 0; repeat: true
        onTriggered: {
            root.now = Date.now();
            if (root.end > 0 && root.now >= root.end) {
                root.api.notify(root.label + " finished", "Time for a break.", "alarm");
                root.end = 0;
                state.setText(JSON.stringify({ end: 0, label: "" }));
            }
        }
    }

    Rectangle { anchors.fill: parent; radius: 6; color: Qt.rgba(1, 0.55, 0.45, 0.18) }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5
        Text { anchors.verticalCenter: parent.verticalCenter; text: "timer"; color: root.theme.text; font { family: root.theme.iconFont; pixelSize: 15 } }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: T.format(root.end - root.now)
            color: root.theme.text
            font { family: root.theme.font; pixelSize: 12; weight: Font.DemiBold; features: { "tnum": 1 } }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: state.setText(JSON.stringify({ end: 0, label: "" })) }
}
