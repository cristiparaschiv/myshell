import QtQuick
import Quickshell.Io
import "Timer.js" as T

// Start a focus session (25/50 min) or a break (5 min).
Item {
    id: root
    property var api
    property var theme
    property var manifest

    property real end: 0
    property real now: Date.now()
    implicitHeight: 64

    FileView {
        id: state
        path: root.api.dataDir(root.manifest.id) + "/state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.end = JSON.parse(text()).end; } catch (e) {} }
    }
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = Date.now() }
    function start(min, label) { state.setText(JSON.stringify({ end: Date.now() + min * 60000, label })); }

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Qt.rgba(1, 1, 1, 0.07)
        Text {
            id: icon
            anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
            text: "timer"; color: root.theme.accent
            font { family: root.theme.iconFont; pixelSize: 24 }
        }
        Column {
            anchors { left: icon.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
            Text { text: "Focus"; color: root.theme.text; font { family: root.theme.font; pixelSize: 13; weight: Font.DemiBold } }
            Text {
                text: root.end > root.now ? T.format(root.end - root.now) + " left" : "Not running"
                color: root.theme.textDim
                font { family: root.theme.font; pixelSize: 11 }
            }
        }
        Row {
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            spacing: 6
            Repeater {
                model: root.end > root.now
                    ? [{ label: "Stop", run: () => state.setText(JSON.stringify({ end: 0, label: "" })) }]
                    : [{ label: "25m", run: () => root.start(25, "Focus") }, { label: "50m", run: () => root.start(50, "Focus") },
                       { label: "Break", run: () => root.start(5, "Break") }]
                Rectangle {
                    required property var modelData
                    width: l.implicitWidth + 18; height: 28; radius: 14
                    color: h.hovered ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10)
                    Text { id: l; anchors.centerIn: parent; text: modelData.label; color: root.theme.text; font { family: root.theme.font; pixelSize: 12; weight: Font.Medium } }
                    HoverHandler { id: h }
                    TapHandler { onTapped: modelData.run() }
                }
            }
        }
    }
}
