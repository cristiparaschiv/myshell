import QtQuick

// Animated wallpaper. The image is a pure function of (time, progress, seed),
// so two instances given the same inputs render identical pixels. That is how
// the lock screen hands over to the desktop without a visible seam.
//
// Time source:
//   baseTime < 0          follow the wall clock (greeter)
//   baseTime >= 0, live   baseTime + seconds since baseEpoch (lock screen)
//   baseTime >= 0, !live  fixed frame at baseTime, no redraws (desktop)
// endTime >= 0 clamps the clock so an animation can land on a known frame.
Item {
    id: root

    property real progress: 0          // 0 = login look, 1 = session look
    property real seed: 0.37
    // [la, lb, lc, sa, sb, sc] as [r, g, b] in 0..1 (see Palettes.qml).
    property var palette: Palettes.defaultColors
    function vec(i) { const c = palette[i]; return Qt.vector4d(c[0], c[1], c[2], 1); }
    property point origin: Qt.point(0.5, 0.64)
    // Render below native resolution and upscale; the image is soft anyway.
    property real renderScale: 0.5

    property bool live: true
    property real baseTime: -1
    property real baseEpoch: 0         // ms (Date.now()) at which baseTime was current
    property real endTime: -1

    function wallTime() {
        return (Date.now() % 86400000) / 1000;
    }
    function currentTime() {
        let t = baseTime < 0 ? wallTime()
              : live ? baseTime + (Date.now() - baseEpoch) / 1000
              : baseTime;
        if (endTime >= 0) t = Math.min(t, endTime);
        return t;
    }
    function refresh() { fx.time = currentTime(); }

    onBaseTimeChanged: refresh()
    onBaseEpochChanged: refresh()
    onEndTimeChanged: refresh()
    onLiveChanged: refresh()

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(root.width * root.renderScale)),
                                   Math.max(1, Math.ceil(root.height * root.renderScale)))

        ShaderEffect {
            id: fx
            anchors.fill: parent

            property real time: root.currentTime()
            property real progress: root.progress
            property real seed: root.seed
            property vector2d resolution: Qt.vector2d(root.width, root.height)
            property vector2d origin: Qt.vector2d(root.origin.x, root.origin.y)
            property vector4d la: root.vec(0)
            property vector4d lb: root.vec(1)
            property vector4d lc: root.vec(2)
            property vector4d sa: root.vec(3)
            property vector4d sb: root.vec(4)
            property vector4d sc: root.vec(5)

            fragmentShader: Qt.resolvedUrl("../shaders/wallpaper.frag.qsb")
        }
    }

    FrameAnimation {
        running: root.visible && root.live
        onTriggered: root.refresh()
    }
}
