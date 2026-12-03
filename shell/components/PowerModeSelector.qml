import QtQuick
import Quickshell.Services.UPower

// Power Saver / Balanced / Performance (power-profiles-daemon).
Column {
    id: root
    property var theme
    spacing: 6

    Text {
        text: "Power Mode"
        color: root.theme.textDim
        font { family: root.theme.font; pixelSize: 11; weight: Font.DemiBold }
    }
    Row {
        width: parent.width
        spacing: 6
        Repeater {
            model: [
                { profile: PowerProfile.PowerSaver, icon: "eco", label: "Saver" },
                { profile: PowerProfile.Balanced, icon: "balance", label: "Balanced" },
                { profile: PowerProfile.Performance, icon: "bolt", label: "Performance" },
            ]
            Rectangle {
                required property var modelData
                readonly property bool on: PowerProfiles.profile === modelData.profile
                readonly property bool available: modelData.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                width: (root.width - 12) / 3
                height: 54
                radius: 12
                opacity: available ? 1 : 0.35
                color: on ? Qt.rgba(root.theme.accent.r, root.theme.accent.g, root.theme.accent.b, 0.9)
                          : (h.hovered && available ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07))
                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.icon
                        color: parent.parent.on ? "#0b0e1c" : root.theme.text
                        font { family: root.theme.iconFont; pixelSize: 18 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: modelData.label
                        color: parent.parent.on ? "#0b0e1c" : root.theme.textDim
                        font { family: root.theme.font; pixelSize: 11; weight: Font.Medium }
                    }
                }
                HoverHandler { id: h }
                TapHandler { enabled: parent.available; onTapped: PowerProfiles.profile = modelData.profile }
            }
        }
    }
}
