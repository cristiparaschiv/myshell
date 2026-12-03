import QtQuick
import Quickshell
import Quickshell.Io

// Weather + sun times from Open-Meteo (free, no account/key) for the
// location set in Settings. Refreshes every 30 minutes.
// Also the source of today's sunrise/sunset (Night Light, live wallpaper);
// without a location those default to 07:00 / 19:00.
Scope {
    id: root

    required property var settings
    readonly property bool hasLocation: settings.locationName !== ""
    readonly property bool fahrenheit: settings.temperatureUnit === "fahrenheit"

    property var current: null        // { temp, feels, code, isDay, wind, humidity }
    property var hourly: []           // next 24 h: [{ time: Date, temp, code, precip, isDay }]
    property var daily: []            // 7 days: [{ date: Date, min, max, code, precip }]
    property date sunrise: today(7, 0)
    property date sunset: today(19, 0)
    property bool loading: false
    property string error: ""

    function today(h, m) { const d = new Date(); d.setHours(h, m, 0, 0); return d; }

    // WMO weather code -> description + icons (Material glyph for the bar,
    // Papirus colour icon for the panel).
    function describe(code, isDay) {
        const night = isDay === false || isDay === 0;
        const t = [
            [[0], "Clear", night ? "nights_stay" : "wb_sunny", night ? "weather-clear-night" : "weather-clear"],
            [[1, 2], "Partly cloudy", night ? "nights_stay" : "filter_drama", night ? "weather-few-clouds-night" : "weather-few-clouds"],
            [[3], "Cloudy", "cloud", "weather-overcast"],
            [[45, 48], "Fog", "blur_on", "weather-fog"],
            [[51, 53, 55, 56, 57], "Drizzle", "grain", "weather-showers-scattered"],
            [[61, 63, 65, 66, 67, 80, 81, 82], "Rain", "umbrella", "weather-showers"],
            [[71, 73, 75, 77, 85, 86], "Snow", "ac_unit", "weather-snow"],
            [[95, 96, 99], "Thunderstorm", "flash_on", "weather-storm"],
        ];
        const hit = t.find(r => r[0].includes(code)) || [[], "—", "cloud", "weather-overcast"];
        return { text: hit[1], glyph: hit[2], icon: hit[3] };
    }

    function url() {
        const s = settings;
        return "https://api.open-meteo.com/v1/forecast?latitude=" + s.latitude + "&longitude=" + s.longitude
            + "&current=temperature_2m,apparent_temperature,weather_code,is_day,wind_speed_10m,relative_humidity_2m"
            + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max"
            + "&timezone=auto&forecast_days=7"
            + (fahrenheit ? "&temperature_unit=fahrenheit&wind_speed_unit=mph" : "");
    }

    function refresh() {
        if (!hasLocation || fetcher.running) return;
        loading = true;
        fetcher.command = ["curl", "-fsS", "--max-time", "15", url()];
        fetcher.running = true;
    }

    Process {
        id: fetcher
        stdout: StdioCollector {
            onStreamFinished: {
                root.loading = false;
                let d;
                try { d = JSON.parse(text); } catch (e) { root.error = "Couldn't load the forecast"; return; }
                root.error = "";
                const c = d.current;
                root.current = { temp: Math.round(c.temperature_2m), feels: Math.round(c.apparent_temperature),
                                 code: c.weather_code, isDay: c.is_day === 1,
                                 wind: Math.round(c.wind_speed_10m), humidity: c.relative_humidity_2m };
                const now = Date.now();
                const h = d.hourly, hours = [];
                for (let i = 0; i < h.time.length && hours.length < 24; i++) {
                    const t = new Date(h.time[i]);
                    if (t.getTime() < now - 3600000) continue;
                    hours.push({ time: t, temp: Math.round(h.temperature_2m[i]), code: h.weather_code[i],
                                 precip: h.precipitation_probability[i], isDay: h.is_day[i] === 1 });
                }
                root.hourly = hours;
                const dl = d.daily;
                root.daily = dl.time.map((t, i) => ({ date: new Date(t + "T12:00"), min: Math.round(dl.temperature_2m_min[i]),
                    max: Math.round(dl.temperature_2m_max[i]), code: dl.weather_code[i], precip: dl.precipitation_probability_max[i] }));
                root.sunrise = new Date(dl.sunrise[0]);
                root.sunset = new Date(dl.sunset[0]);
            }
        }
        onExited: code => { if (code !== 0) { root.loading = false; root.error = "Offline"; } }
    }

    Timer { interval: 30 * 60 * 1000; running: root.hasLocation; repeat: true; onTriggered: root.refresh() }
    Timer { id: soon; interval: 1500; onTriggered: root.refresh() }
    Connections {
        target: root.settings
        function onLatitudeChanged() { soon.restart(); }
        function onLongitudeChanged() { soon.restart(); }
        function onTemperatureUnitChanged() { soon.restart(); }
        function onLoadedChanged() { soon.restart(); }
    }
}
