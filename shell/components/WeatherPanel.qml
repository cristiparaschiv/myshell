import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

// Forecast popover from the bar: now, next 12 hours, 7 days.
PopupWindow {
    id: wp

    property var theme
    required property var weather
    signal locationRequested()

    function toggle(item) {
        if (visible) { visible = false; return; }
        anchor.item = item;
        weather.refresh();
        visible = true;
    }

    anchor.edges: Edges.Bottom | Edges.Right
    anchor.gravity: Edges.Bottom | Edges.Left
    anchor.margins.top: 6
    grabFocus: true
    color: "transparent"
    implicitWidth: 360
    implicitHeight: col.implicitHeight + 28

    BackgroundEffect.blurRegion: Region { item: bg; radius: 20 }

    readonly property var w: weather
    readonly property string unit: "°"

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: 20
        color: wp.theme.glassStrong
        border.color: wp.theme.glassBorder
        border.width: 1

        Column {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
            spacing: 12

            // No location yet.
            Column {
                visible: !wp.w.hasLocation
                width: parent.width
                spacing: 10
                Text {
                    width: parent.width
                    wrapMode: Text.Wrap
                    text: "Set your location to see the weather."
                    color: wp.theme.text
                    font { family: wp.theme.font; pixelSize: 14 }
                }
                Rectangle {
                    width: 150; height: 32; radius: 16
                    color: wp.theme.accent
                    Text { anchors.centerIn: parent; text: "Choose location"; color: "#0b0e1c"; font { family: wp.theme.font; pixelSize: 12; weight: Font.DemiBold } }
                    TapHandler { onTapped: { wp.visible = false; wp.locationRequested(); } }
                }
            }

            // Now
            Item {
                visible: wp.w.hasLocation && !!wp.w.current
                width: parent.width
                height: 84
                IconImage {
                    id: big
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                    implicitSize: 64
                    source: wp.w.current ? Quickshell.iconPath(wp.w.describe(wp.w.current.code, wp.w.current.isDay).icon, "weather-overcast") : ""
                }
                Column {
                    anchors { left: big.right; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    Text {
                        text: wp.w.current ? wp.w.current.temp + wp.unit : ""
                        color: wp.theme.text
                        font { family: "Inter Display"; pixelSize: 40; weight: Font.Light }
                    }
                    Text {
                        text: wp.w.current ? wp.w.describe(wp.w.current.code, wp.w.current.isDay).text : ""
                        color: wp.theme.text
                        font { family: wp.theme.font; pixelSize: 13; weight: Font.Medium }
                    }
                }
                Column {
                    anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                    spacing: 2
                    Text {
                        anchors.right: parent.right
                        text: wp.w.settings.locationName
                        color: wp.theme.text
                        font { family: wp.theme.font; pixelSize: 13; weight: Font.DemiBold }
                    }
                    Text {
                        anchors.right: parent.right
                        text: wp.w.daily.length ? "H " + wp.w.daily[0].max + wp.unit + "  L " + wp.w.daily[0].min + wp.unit : ""
                        color: wp.theme.textDim
                        font { family: wp.theme.font; pixelSize: 12 }
                    }
                    Text {
                        anchors.right: parent.right
                        text: wp.w.current ? "Feels " + wp.w.current.feels + wp.unit + " · " + wp.w.current.humidity + "%" : ""
                        color: wp.theme.textDim
                        font { family: wp.theme.font; pixelSize: 12 }
                    }
                }
            }

            // Next 12 hours
            Rectangle {
                visible: wp.w.hourly.length > 0
                width: parent.width
                height: 92
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.06)
                Row {
                    anchors.centerIn: parent
                    spacing: 0
                    Repeater {
                        model: wp.w.hourly.filter((h, i) => i % 2 === 0).slice(0, 6)
                        Column {
                            required property var modelData
                            required property int index
                            width: (wp.width - 28 - 16) / 6
                            spacing: 4
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: index === 0 ? "Now" : Qt.formatTime(modelData.time, "HH")
                                color: wp.theme.textDim
                                font { family: wp.theme.font; pixelSize: 11 }
                            }
                            IconImage {
                                anchors.horizontalCenter: parent.horizontalCenter
                                implicitSize: 26
                                source: Quickshell.iconPath(wp.w.describe(modelData.code, modelData.isDay).icon, "weather-overcast")
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: modelData.temp + wp.unit
                                color: wp.theme.text
                                font { family: wp.theme.font; pixelSize: 13; weight: Font.Medium }
                            }
                        }
                    }
                }
            }

            // 7 days: low–high bars on a shared scale.
            Column {
                visible: wp.w.daily.length > 0
                width: parent.width
                spacing: 2
                readonly property real lo: Math.min.apply(null, wp.w.daily.map(d => d.min))
                readonly property real hi: Math.max.apply(null, wp.w.daily.map(d => d.max))
                Repeater {
                    model: wp.w.daily
                    Item {
                        id: day
                        required property var modelData
                        required property int index
                        width: parent.width
                        height: 30
                        readonly property real span: Math.max(1, parent.hi - parent.lo)
                        Text {
                            id: dname
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            text: day.index === 0 ? "Today" : Qt.formatDate(day.modelData.date, "ddd")
                            color: wp.theme.text
                            font { family: wp.theme.font; pixelSize: 13 }
                        }
                        IconImage {
                            id: dicon
                            anchors { left: dname.right; verticalCenter: parent.verticalCenter }
                            implicitSize: 20
                            source: Quickshell.iconPath(wp.w.describe(day.modelData.code, true).icon, "weather-overcast")
                        }
                        Text {
                            id: dmin
                            anchors { left: dicon.right; leftMargin: 14; verticalCenter: parent.verticalCenter }
                            width: 34
                            horizontalAlignment: Text.AlignRight
                            text: day.modelData.min + wp.unit
                            color: wp.theme.textDim
                            font { family: wp.theme.font; pixelSize: 12 }
                        }
                        Rectangle {
                            id: track
                            anchors { left: dmin.right; leftMargin: 10; right: dmax.left; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            height: 5; radius: 3
                            color: Qt.rgba(1, 1, 1, 0.10)
                            Rectangle {
                                x: track.width * (day.modelData.min - day.parent.lo) / day.span
                                width: Math.max(6, track.width * (day.modelData.max - day.modelData.min) / day.span)
                                height: parent.height; radius: 3
                                gradient: Gradient {
                                    orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: "#7fd3e6" }
                                    GradientStop { position: 1; color: "#f0cf8a" }
                                }
                            }
                        }
                        Text {
                            id: dmax
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            width: 34
                            horizontalAlignment: Text.AlignRight
                            text: day.modelData.max + wp.unit
                            color: wp.theme.text
                            font { family: wp.theme.font; pixelSize: 12; weight: Font.Medium }
                        }
                    }
                }
            }

            Text {
                visible: wp.w.error !== ""
                text: wp.w.error
                color: "#ffcf8a"
                font { family: wp.theme.font; pixelSize: 12 }
            }
            Text {
                visible: wp.w.hasLocation
                anchors.right: parent.right
                text: "Open-Meteo"
                color: Qt.rgba(1, 1, 1, 0.35)
                font { family: wp.theme.font; pixelSize: 10 }
            }
        }
    }
}
