import QtQuick

// Segmented control. options: [{ value, label }]
Rectangle {
    id: root
    property var theme
    property var options: []
    property var value
    signal picked(var value)

    implicitWidth: row.implicitWidth + 6
    implicitHeight: 30
    radius: 8
    color: Qt.rgba(1, 1, 1, 0.08)

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: root.options
            Rectangle {
                required property var modelData
                readonly property bool on: modelData.value === root.value
                width: Math.max(56, label.implicitWidth + 22)
                height: 24
                radius: 6
                color: on ? Qt.rgba(1, 1, 1, 0.20) : (h.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
                Text {
                    id: label
                    anchors.centerIn: parent
                    text: modelData.label
                    color: root.theme.text
                    font { family: root.theme.font; pixelSize: 12; weight: parent.on ? Font.DemiBold : Font.Normal }
                }
                HoverHandler { id: h }
                TapHandler { onTapped: root.picked(modelData.value) }
            }
        }
    }
}
