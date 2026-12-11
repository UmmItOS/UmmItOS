pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property string location: ""
    property var data: null
    property bool failed: false

    readonly property bool ready: data !== null
    readonly property int hour: clock.date.getHours()
    readonly property var now: data?.current_condition?.[0] ?? null
    readonly property var today: data?.weather?.[0] ?? null
    readonly property string matched: [data?.nearest_area?.[0]?.areaName?.[0]?.value, data?.nearest_area?.[0]?.country?.[0]?.value].filter(v => v).join(", ")
    readonly property string temp: now?.temp_C ?? ""
    readonly property string wttrLang: I18n.lang === "en" ? "" : "zh-tw"
    readonly property string condition: (now?.["lang_" + wttrLang]?.[0]?.value ?? now?.weatherDesc?.[0]?.value ?? "").trim()
    readonly property int code: Number(now?.weatherCode ?? 113)
    readonly property string high: today?.maxtempC ?? ""
    readonly property string low: today?.mintempC ?? ""

    readonly property var hours: {
        if (!data)
            return [];
        const hour = root.hour;
        const out = [{
                label: "Now",
                temp: temp,
                code: code,
                hour: hour
            }];
        for (let day = 0; day < 2 && out.length < 5; day++) {
            for (const h of data.weather?.[day]?.hourly ?? []) {
                const at = Number(h.time) / 100;
                if (day === 0 && at <= hour)
                    continue;
                out.push({
                    label: String(at).padStart(2, "0") + ":00",
                    temp: h.tempC,
                    code: Number(h.weatherCode),
                    hour: at
                });
                if (out.length === 5)
                    break;
            }
        }
        return out;
    }

    function icon(code: int, hour: int): string {
        const night = hour < 6 || hour >= 18;
        if (code === 113)
            return night ? "clear_night" : "sunny";
        if (code === 116)
            return night ? "partly_cloudy_night" : "partly_cloudy_day";
        if (code === 119 || code === 122)
            return "cloud";
        if ([143, 248, 260].includes(code))
            return "foggy";
        if ([200, 386, 389, 392, 395].includes(code))
            return "thunderstorm";
        if ([179, 182, 185, 227, 230, 281, 284, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377].includes(code))
            return "weather_snowy";
        return "rainy";
    }

    function refresh(): void {
        if (location === "" || fetch.running)
            return;
        fetch.place = location;
        fetch.lang = wttrLang;
        fetch.running = true;
    }

    function setLocation(place: string): void {
        location = place.trim();
        locationFile.setText(location);
        data = null;
        failed = false;
        refresh();
    }

    SystemClock {
        id: clock

        precision: SystemClock.Hours
    }

    Process {
        id: fetch

        property string place
        property string lang

        onExited: code => {
            if (fetch.place !== root.location || fetch.lang !== root.wttrLang)
                Qt.callLater(root.refresh);
            else if (code === 22)
                root.failed = true;
            else if (code !== 0)
                retry.restart();
        }

        command: ["curl", "-sf", "--max-time", "15", "https://wttr.in/" + encodeURIComponent(place) + "?format=j1" + (lang !== "" ? "&lang=" + lang : "")]

        stdout: StdioCollector {
            onStreamFinished: {
                if (fetch.place !== root.location || text.trim() === "")
                    return;
                try {
                    root.data = JSON.parse(text);
                    root.failed = false;
                } catch (e) {
                    root.failed = true;
                }
            }
        }
    }

    FileView {
        id: locationFile

        onLoaded: {
            root.location = text().trim();
            root.refresh();
        }

        path: Quickshell.statePath("weather-location.txt")
        printErrors: false
        blockWrites: false
    }

    Connections {
        function onLangChanged(): void {
            root.refresh();
        }

        target: I18n
    }

    Connections {
        function onWoke(): void {
            root.refresh();
        }

        target: Wake
    }

    Timer {
        id: retry

        onTriggered: root.refresh()

        interval: Theme.duration.weatherRetry
    }

    Timer {
        onTriggered: root.refresh()

        running: true
        repeat: true
        interval: Theme.duration.weatherRefresh
    }

    IpcHandler {
        function setLocation(place: string): void {
            root.setLocation(place);
        }

        function refresh(): void {
            root.refresh();
        }

        target: "weather"
    }
}
