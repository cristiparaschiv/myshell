import QtQuick

// iOS/macOS-style toggle switch.
Item {
    id: root
    property var theme
    property bool checked: false
    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 24

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.checked ? root.theme.accent : Qt.rgba(1, 1, 1, 0.18)
        Behavior on color { ColorAnimation { duration: 150 } }
        Rectangle {
            width: parent.height - 4; height: width; radius: width / 2
            y: 2
            x: root.checked ? parent.width - width - 2 : 2
            color: "white"
            Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        }
    }
    TapHandler { onTapped: root.toggled(!root.checked) }
}
