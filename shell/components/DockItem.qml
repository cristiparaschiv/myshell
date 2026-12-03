import QtQuick
import Quickshell
import Quickshell.Widgets

// One dock icon: app icon (or a Material glyph), running dot, hover label,
// launch bounce. Size is driven by the dock's magnification.
Item {
    id: root

    property var theme
    property var app: null            // { key, entry, windows, pinned } or null for glyph items
    property string glyph: ""         // Material icon name for non-app items (launcher)
    property string iconName: ""      // themed icon for non-app items (trash)
    property bool badge: false        // small accent dot (e.g. trash has items)
    property string title: app && app.entry ? app.entry.name : (app ? app.key : "")
    property real size: 48
    property bool hovered: false
    signal activated()
    signal menuRequested()

    width: size
    height: size

    function bounce() { bounceAnim.restart(); }

    Item {
        id: visual
        width: root.size
        height: root.size

        IconImage {
            anchors.fill: parent
            visible: root.glyph === ""
            source: root.iconName ? Quickshell.iconPath(root.iconName, "user-trash")
                : root.app && root.app.entry
                ? Quickshell.iconPath(root.app.entry.icon, "application-x-executable")
                : Quickshell.iconPath("application-x-executable")
            mipmap: true
        }

        Rectangle {
            visible: root.glyph !== ""
            anchors.fill: parent
            anchors.margins: root.size * 0.06
            radius: width * 0.28
            gradient: Gradient {
                GradientStop { position: 0; color: "#6f7cf6" }
                GradientStop { position: 1; color: "#b46ee8" }
            }
            Text {
                anchors.centerIn: parent
                text: root.glyph
                color: "white"
                font { family: root.theme.iconFont; pixelSize: root.size * 0.5 }
            }
        }

        SequentialAnimation {
            id: bounceAnim
            loops: 2
            NumberAnimation { target: visual; property: "y"; to: -root.size * 0.35; duration: 260; easing.type: Easing.OutQuad }
            NumberAnimation { target: visual; property: "y"; to: 0; duration: 260; easing.type: Easing.InQuad }
        }
    }

    Rectangle {
        visible: root.badge
        width: Math.max(8, root.size * 0.2); height: width; radius: width / 2
        x: visual.x + root.size - width * 0.9
        y: visual.y + width * 0.1
        color: root.theme.accent
        border.color: Qt.rgba(0, 0, 0, 0.35)
        border.width: 1
    }

    // Running indicator.
    Rectangle {
        visible: !!(root.app && root.app.windows.length > 0)
        width: 4; height: 4; radius: 2
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: 3 }
        color: root.theme.text
        opacity: 0.85
    }

    // Name label above the icon while hovered.
    Rectangle {
        visible: root.hovered && root.title !== ""
        anchors { horizontalCenter: parent.horizontalCenter; bottom: visual.top; bottomMargin: 10 }
        width: label.implicitWidth + 18
        height: 24
        radius: 7
        color: root.theme.glassStrong
        border.color: root.theme.glassBorder
        Text {
            id: label
            anchors.centerIn: parent
            text: root.title
            color: root.theme.text
            font { family: root.theme.font; pixelSize: 12; weight: Font.Medium }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        onContainsMouseChanged: root.hovered = containsMouse
        onClicked: mouse => mouse.button === Qt.RightButton ? root.menuRequested() : root.activated()
    }
}
