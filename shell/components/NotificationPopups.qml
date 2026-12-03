import QtQuick
import Quickshell
import Quickshell.Wayland

// Banners in the top-right corner of the primary screen.
PanelWindow {
    id: win

    required property var service           // Notifications
    property var theme

    screen: Quickshell.screens[0]
    anchors { top: true; right: true }
    margins { top: theme.barHeight + 8; right: 10 }
    implicitWidth: 360
    implicitHeight: Math.max(1, col.implicitHeight)
    visible: service.activePopups.length > 0
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "myshell-notifications"

    BackgroundEffect.blurRegion: Region { item: col; radius: 16 }

    Column {
        id: col
        width: parent.width
        spacing: 8

        Repeater {
            model: win.service.activePopups

            NotificationCard {
                id: card
                required property var modelData
                notification: modelData
                theme: win.theme
                service: win.service
                popup: true
                color: win.theme.glassSolid
                onTimedOut: win.service.hidePopup(modelData)

                // Slide in from the right.
                transform: Translate { id: slideIn; x: 40 }
                opacity: 0
                Component.onCompleted: { enter.start(); }
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: slideIn; property: "x"; to: 0; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: card; property: "opacity"; to: 1; duration: 200 }
                }
            }
        }
    }
}
