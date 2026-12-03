import QtQuick

// Shared look. Instantiate once and pass around (no singletons needed).
QtObject {
    property string font: "Inter"             // from Settings
    readonly property string iconFont: "Material Icons"

    readonly property color text: "#f2f4ff"
    readonly property color textDim: Qt.rgba(1, 1, 1, 0.6)
    readonly property color glass: Qt.rgba(0.08, 0.09, 0.16, 0.42)
    readonly property color glassStrong: Qt.rgba(0.09, 0.10, 0.18, 0.72)
    // For surfaces that may sit over bright windows (banners).
    readonly property color glassSolid: Qt.rgba(0.09, 0.10, 0.18, 0.90)
    readonly property color glassBorder: Qt.rgba(1, 1, 1, 0.16)
    readonly property color hover: Qt.rgba(1, 1, 1, 0.12)
    property color accent: "#9fb4ff"          // from Settings

    readonly property int barHeight: 30
    readonly property int radius: 18
}
