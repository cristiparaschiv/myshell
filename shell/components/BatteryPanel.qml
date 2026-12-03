import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.UPower

// Battery popover: charge, time remaining, power mode, low-power option.
PopupWindow {
    id: bp

    property var theme
    property var settings
    signal settingsRequested()

    function toggle(item) {
        if (visible) { visible = false; return; }
        anchor.item = item;
        visible = true;
    }

    anchor.edges: Edges.Bottom | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Left
    anchor.margins.top: 6
    grabFocus: true
    color: "transparent"
    implicitWidth: 320
    implicitHeight: col.implicitHeight + 28
    BackgroundEffect.blurRegion: Region { item: bg; radius: 20 }

    readonly property var dev: UPower.displayDevice
    readonly property real pct: dev ? (dev.percentage > 1 ? dev.percentage / 100 : dev.percentage) : 0

    function duration(s) {
        if (!s || s <= 0) return "";
        const h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60);
        return h ? h + " h " + m + " min" : m + " min";
    }
    readonly property string status: {
        if (!dev) return "";
        switch (dev.state) {
        case UPowerDeviceState.Charging: return "Charging" + (dev.timeToFull > 0 ? " · full in " + duration(dev.timeToFull) : "");
        case UPowerDeviceState.FullyCharged: return "Fully charged";
        case UPowerDeviceState.PendingCharge: return "Plugged in, not charging";
        case UPowerDeviceState.Discharging: return dev.timeToEmpty > 0 ? duration(dev.timeToEmpty) + " remaining" : "On battery";
        default: return UPower.onBattery ? "On battery" : "Plugged in";
        }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: 20
        color: bp.theme.glassStrong
        border.color: bp.theme.glassBorder
        border.width: 1

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 12

            Row {
                spacing: 12
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(bp.pct * 100) + "%"
                    color: bp.theme.text
                    font { family: "Inter Display"; pixelSize: 34; weight: Font.Light }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    Text {
                        text: UPower.onBattery ? "Battery" : "Power adapter"
                        color: bp.theme.text
                        font { family: bp.theme.font; pixelSize: 13; weight: Font.DemiBold }
                    }
                    Text {
                        text: bp.status
                        color: bp.theme.textDim
                        font { family: bp.theme.font; pixelSize: 12 }
                    }
                }
            }

            // Charge bar
            Rectangle {
                width: parent.width; height: 8; radius: 4
                color: Qt.rgba(1, 1, 1, 0.12)
                Rectangle {
                    width: parent.width * bp.pct; height: parent.height; radius: 4
                    color: bp.pct <= 0.15 && UPower.onBattery ? "#f2788e"
                         : PowerProfiles.profile === PowerProfile.PowerSaver ? "#f0cf8a" : "#8fd6a0"
                }
            }

            PowerModeSelector { width: parent.width; theme: bp.theme }

            Item {
                width: parent.width; height: 30
                visible: !!bp.settings
                Text {
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    text: "Power Saver below 20% on battery"
                    color: bp.theme.text
                    font { family: bp.theme.font; pixelSize: 12 }
                }
                UiSwitch {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    theme: bp.theme
                    checked: !!bp.settings && bp.settings.autoPowerSaver
                    onToggled: c => bp.settings.autoPowerSaver = c
                }
            }

            Text {
                text: "Power settings…"
                color: ph.hovered ? bp.theme.text : bp.theme.accent
                font { family: bp.theme.font; pixelSize: 12; weight: Font.Medium }
                HoverHandler { id: ph; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { bp.visible = false; bp.settingsRequested(); } }
            }
        }
    }
}
