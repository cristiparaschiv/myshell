import QtQuick

// Control-center toggle: round icon (accent when on), title, subtitle.
// Optional chevron area on the right emits `expand()`.
Rectangle {
    id: tile

    property var theme
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property bool active: false
    property bool available: true
    property bool expandable: false
    property bool expanded: false
    signal toggled()
    signal expand()

    implicitHeight: 60
    radius: 14
    color: Qt.rgba(1, 1, 1, hover.hovered && available ? 0.12 : 0.07)
    opacity: available ? 1 : 0.45
    Behavior on color { ColorAnimation { duration: 120 } }

    HoverHandler { id: hover }

    Rectangle {
        id: bubble
        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
        width: 34; height: 34; radius: 17
        color: tile.active ? tile.theme.accent : Qt.rgba(1, 1, 1, 0.14)
        Behavior on color { ColorAnimation { duration: 150 } }
        Text {
            anchors.centerIn: parent
            text: tile.icon
            color: tile.active ? "#0b0e1c" : tile.theme.text
            font { family: tile.theme.iconFont; pixelSize: 19 }
        }
        // Exclusive grab: a tap on the bubble must not also reach the tile.
        TapHandler { enabled: tile.available; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: tile.toggled() }
    }

    Column {
        anchors { left: bubble.right; leftMargin: 10; right: chevron.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
        spacing: 1
        Text {
            width: parent.width
            text: tile.title
            elide: Text.ElideRight
            color: tile.theme.text
            font { family: tile.theme.font; pixelSize: 13; weight: Font.DemiBold }
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: tile.subtitle
            elide: Text.ElideRight
            color: tile.theme.textDim
            font { family: tile.theme.font; pixelSize: 11 }
        }
    }

    // Clicking the text area toggles too (or expands, if expandable).
    TapHandler {
        enabled: tile.available
        onTapped: tile.expandable ? tile.expand() : tile.toggled()
    }

    Text {
        id: chevron
        anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
        visible: tile.expandable
        width: visible ? implicitWidth : 0
        text: tile.expanded ? "expand_less" : "chevron_right"
        color: tile.theme.textDim
        font { family: tile.theme.iconFont; pixelSize: 18 }
    }
}
