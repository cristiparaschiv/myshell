import QtQuick

// Bar item: optional Material icon + optional label, hover highlight.
Item {
    id: root

    property var theme
    property string icon: ""
    property int iconSize: 16
    property string label: ""
    property bool bold: false
    signal clicked()
    signal scrolled(int delta)

    implicitWidth: row.implicitWidth + 16
    implicitHeight: theme.barHeight - 6
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: root.theme.hover
        opacity: mouse.containsMouse || mouse.pressed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        Text {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.icon
            color: root.theme.text
            font { family: root.theme.iconFont; pixelSize: root.iconSize }
        }
        Text {
            visible: root.label !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.theme.text
            font { family: root.theme.font; pixelSize: 13; weight: root.bold ? Font.DemiBold : Font.Medium }
        }
    }

    readonly property bool hovered: mouse.containsMouse

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
        onWheel: wheel => root.scrolled(wheel.angleDelta.y)
    }
}
