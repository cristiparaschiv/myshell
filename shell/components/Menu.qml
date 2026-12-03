import QtQuick
import Quickshell
import Quickshell.Wayland

// Glass popup menu. items: [{ text, action: fn, enabled? } | { separator: true }]
// Open with open(item, "below" | "above"); closes on selection or outside click.
PopupWindow {
    id: menu

    property var items: []
    property var theme: Theme {}
    property string placement: "below"

    function open(item, where) {
        placement = where || "below";
        anchor.item = item;
        visible = true;
    }

    anchor.edges: placement === "below" ? Edges.Bottom | Edges.Left : Edges.Top | Edges.Left
    anchor.gravity: placement === "below" ? Edges.Bottom | Edges.Right : Edges.Top | Edges.Right
    anchor.margins.top: placement === "below" ? 4 : 0
    anchor.margins.bottom: placement === "above" ? 8 : 0
    grabFocus: true
    color: "transparent"
    property int menuWidth: 220
    implicitWidth: menuWidth
    implicitHeight: col.implicitHeight + 12

    BackgroundEffect.blurRegion: Region { item: bg; radius: 10 }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: 10
        color: menu.theme.glassStrong
        border.color: menu.theme.glassBorder
        border.width: 1

        Column {
            id: col
            anchors.fill: parent
            anchors.margins: 6

            Repeater {
                model: menu.items
                Item {
                    required property var modelData
                    readonly property bool sep: !!modelData.separator
                    readonly property bool on: modelData.enabled !== false
                    width: col.width
                    height: sep ? 9 : 28

                    Rectangle {
                        visible: parent.sep
                        anchors.centerIn: parent
                        width: parent.width - 12; height: 1
                        color: Qt.rgba(1, 1, 1, 0.12)
                    }
                    Rectangle {
                        visible: !parent.sep
                        anchors.fill: parent
                        radius: 6
                        color: hover.hovered && parent.on ? menu.theme.accent : "transparent"
                        opacity: 0.85
                    }
                    Text {
                        visible: !parent.sep
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10
                        text: parent.modelData.text || ""
                        color: parent.on ? (hover.hovered ? "#0b0e1c" : menu.theme.text) : menu.theme.textDim
                        font { family: menu.theme.font; pixelSize: 13 }
                        rightPadding: 24
                    }
                    HoverHandler { id: hover; enabled: !parent.sep }
                    TapHandler {
                        enabled: !parent.sep && parent.on
                        onTapped: {
                            menu.visible = false;
                            if (parent.modelData.action) parent.modelData.action();
                        }
                    }
                }
            }
        }
    }
}
