pragma Singleton
import QtQuick
import Quickshell

// Wallpaper palettes and accent colours offered in Settings.
// Each palette: login look [dark, mid, highlight] then session look
// [dark, mid, highlight], as [r, g, b] in 0..1.
Singleton {
    readonly property var presets: [
        { id: "dusk", name: "Dusk", folders: "violet", colors: [
            [0.012, 0.016, 0.045], [0.075, 0.095, 0.290], [0.420, 0.230, 0.720],
            [0.030, 0.045, 0.090], [0.110, 0.300, 0.520], [0.980, 0.580, 0.420] ] },
        { id: "ocean", name: "Ocean", folders: "teal", colors: [
            [0.005, 0.025, 0.040], [0.020, 0.150, 0.220], [0.100, 0.450, 0.560],
            [0.015, 0.060, 0.085], [0.040, 0.330, 0.420], [0.560, 0.950, 0.860] ] },
        { id: "ember", name: "Ember", folders: "deeporange", colors: [
            [0.035, 0.008, 0.020], [0.230, 0.040, 0.110], [0.620, 0.150, 0.260],
            [0.070, 0.025, 0.035], [0.520, 0.150, 0.170], [1.000, 0.650, 0.330] ] },
        { id: "forest", name: "Forest", folders: "green", colors: [
            [0.008, 0.025, 0.020], [0.040, 0.150, 0.110], [0.180, 0.420, 0.300],
            [0.025, 0.060, 0.045], [0.150, 0.360, 0.240], [0.930, 0.840, 0.500] ] },
        { id: "graphite", name: "Graphite", folders: "grey", colors: [
            [0.015, 0.016, 0.020], [0.090, 0.095, 0.115], [0.300, 0.320, 0.380],
            [0.040, 0.042, 0.050], [0.230, 0.240, 0.280], [0.700, 0.760, 0.880] ] },
    ]
    readonly property var defaultColors: presets[0].colors

    function byId(id) { return presets.find(p => p.id === id) || presets[0]; }

    // Time of day: shift a palette with the sun. Night is darker and cooler,
    // day a little brighter, and sunrise/sunset warm the mid and highlight
    // tones. Smooth ramps of an hour around sunrise and sunset.
    function atTime(colors, now, sunrise, sunset) {
        const t = now.getTime(), up = sunrise.getTime(), down = sunset.getTime(), hour = 3600000;
        const ramp = (x, a, b) => Math.max(0, Math.min(1, (x - a) / (b - a)));
        const day = Math.min(ramp(t, up - hour, up + hour), 1 - ramp(t, down - hour, down + hour));
        const bell = c => Math.exp(-Math.pow((t - c) / (0.9 * hour), 2));
        const warm = Math.max(bell(up), bell(down));
        const warmHi = [1.0, 0.56, 0.38], warmMid = [0.42, 0.16, 0.30];
        return colors.map((c, i) => {
            const isHi = i === 2 || i === 5, isMid = i === 1 || i === 4;
            let v = c.map(x => x * (0.74 + 0.36 * day));                       // night 74% -> day 110%
            v = [v[0] * (1 - 0.06 * (1 - day)), v[1], Math.min(1, v[2] * (1 + 0.08 * (1 - day)))];  // cooler at night
            const target = isHi ? warmHi : isMid ? warmMid : null;
            if (target) v = v.map((x, k) => x + (target[k] - x) * warm * (isHi ? 0.5 : 0.3));
            return v.map(x => Math.max(0, Math.min(1, x)));
        });
    }

    readonly property var accents: ["#9fb4ff", "#7fd3e6", "#8fd6a0", "#f0cf8a", "#f2a28e", "#c79bf2"]
}
