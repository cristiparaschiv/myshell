import QtQuick

// macOS-style pill slider with the icon inside the track.
Item {
    id: root

    property var theme
    property string icon: ""
    property real value: 0                 // 0..1
    signal moved(real value)
    signal iconClicked()

    implicitHeight: 28

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.12)
        clip: true

        Rectangle {
            width: Math.max(track.height, track.width * root.value)
            height: parent.height
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.9)
            Behavior on width { enabled: !drag.pressed; NumberAnimation { duration: 120 } }
        }
    }

    Text {
        anchors { left: parent.left; leftMargin: 7; verticalCenter: parent.verticalCenter }
        text: root.icon
        color: "#1b1f33"
        font { family: root.theme.iconFont; pixelSize: 16 }
        TapHandler { onTapped: root.iconClicked() }
    }

    MouseArea {
        id: drag
        anchors.fill: parent
        anchors.leftMargin: 28                  // icon area stays clickable
        preventStealing: true
        function update(mx) {
            const x = mx + anchors.leftMargin;
            root.moved(Math.max(0, Math.min(1, x / root.width)));
        }
        onPressed: mouse => update(mouse.x)
        onPositionChanged: mouse => { if (pressed) update(mouse.x); }
        onWheel: wheel => root.moved(Math.max(0, Math.min(1, root.value + (wheel.angleDelta.y > 0 ? 0.05 : -0.05))))
    }
}
