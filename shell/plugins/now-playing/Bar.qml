import QtQuick
import Quickshell.Services.Mpris

// Current track from any MPRIS player (Spotify, Firefox, Celluloid…).
Item {
    id: root
    property var api
    property var theme
    property var manifest

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) || Mpris.players.values[0] || null
    readonly property string title: player ? (player.trackTitle || player.identity) : ""

    visible: !!player && title !== ""
    implicitWidth: visible ? row.implicitWidth + 16 : 0
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: root.theme.hover
        opacity: mouse.containsMouse ? 1 : 0
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.player && root.player.isPlaying ? "pause" : "play_arrow"
            color: root.theme.text
            font { family: root.theme.iconFont; pixelSize: 16 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 220)
            elide: Text.ElideRight
            text: root.title + (root.player && root.player.trackArtist ? "  ·  " + root.player.trackArtist : "")
            color: root.theme.text
            font { family: root.theme.font; pixelSize: 12; weight: Font.Medium }
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: m => m.button === Qt.RightButton ? root.player.next() : root.player.togglePlaying()
    }
}
