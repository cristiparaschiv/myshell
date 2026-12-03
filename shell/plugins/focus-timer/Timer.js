// Shared state between the bar widget and the control-center section: a tiny
// JSON file in the plugin's data folder ({ "end": <ms epoch> or 0, "label": "" }).
.pragma library
function format(ms) {
    const s = Math.max(0, Math.round(ms / 1000));
    return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
}
