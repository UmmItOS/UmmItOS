pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import ".."

Scope {
    id: root

    property string forced: "auto"
    property bool low: false
    property bool hot: false
    property real temp: NaN
    property var sensors: []
    property var readings: ({})
    readonly property bool active: root.forced === "on" ? true : root.forced === "off" ? false : (root.low || root.hot)
    property bool blurBusy: false
    property bool blurAgain: false
    readonly property string blurMarker: Quickshell.env("XDG_RUNTIME_DIR") + "/ummitos-blur-off-" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    readonly property var device: UPower.displayDevice
    readonly property bool present: (root.device?.isLaptopBattery ?? false) && (root.device?.isPresent ?? false)

    function decide(present: bool, onBattery: bool, pct: real, limit: real, was: bool): bool {
        if (!present || !onBattery || limit <= 0)
            return false;
        const percent = Math.round(pct * 100);
        if (percent < limit)
            return true;
        return percent >= limit + Theme.powerSave.margin ? false : was;
    }

    function decideHot(temp: real, limit: real, was: bool): bool {
        if (limit <= 0 || Number.isNaN(temp))
            return false;
        if (temp >= limit)
            return true;
        return temp <= limit - Theme.powerSave.cooldown ? false : was;
    }

    function blurPlan(active: bool, blurIsOn: bool, ours: bool): string {
        if (active)
            return blurIsOn && !ours ? "off" : "none";
        return ours ? "on" : "none";
    }

    function refreshHot(): void {
        const all = Object.values(root.readings);
        root.temp = all.length ? Math.max(...all) : NaN;
        root.hot = root.decideHot(root.temp, Settings.powerSaveHot, root.hot);
    }

    function applyBlur(): void {
        if (root.blurBusy) {
            root.blurAgain = true;
            return;
        }
        root.blurBusy = true;
        probe.running = true;
    }

    function blurDone(): void {
        root.blurBusy = false;
        if (root.blurAgain) {
            root.blurAgain = false;
            root.applyBlur();
        }
    }

    function refresh(): void {
        root.low = root.decide(root.present, UPower.onBattery, root.device?.percentage ?? 1, Settings.powerSaveBelow, root.low);
    }

    Component.onCompleted: {
        root.refresh();
        finder.running = true;
        root.applyBlur();
    }

    onActiveChanged: root.applyBlur()

    Binding {
        target: Theme
        property: "powerSaving"
        value: root.active
    }

    Connections {
        target: UPower

        function onOnBatteryChanged(): void {
            root.refresh();
        }
    }

    Connections {
        target: root.device

        function onPercentageChanged(): void {
            root.refresh();
        }

        function onIsPresentChanged(): void {
            root.refresh();
        }
    }

    Connections {
        target: Settings

        function onPowerSaveBelowChanged(): void {
            root.refresh();
        }

        function onPowerSaveHotChanged(): void {
            root.refreshHot();
        }
    }

    Process {
        id: finder

        command: ["sh", "-c", 'for h in /sys/class/hwmon/hwmon*; do case "$(cat "$h/name" 2>/dev/null)" in k10temp | coretemp | amdgpu) echo "$h/temp1_input" ;; esac; done']

        stdout: SplitParser {
            onRead: line => root.sensors = root.sensors.concat([line.trim()])
        }
    }

    Instantiator {
        id: gauges

        model: root.sensors

        delegate: FileView {
            id: gauge

            required property string modelData

            path: gauge.modelData
            printErrors: false
            onLoaded: {
                const c = Number(gauge.text()) / 1000;
                if (Number.isFinite(c)) {
                    root.readings = Object.assign({}, root.readings, {
                        [gauge.modelData]: c
                    });
                    root.refreshHot();
                }
            }
        }
    }

    Timer {
        interval: Theme.powerSave.heatPoll
        running: Settings.powerSaveHot > 0 && root.sensors.length > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            for (let i = 0; i < gauges.count; i++)
                gauges.objectAt(i)?.reload();
        }
    }

    Process {
        id: probe

        command: ["sh", "-c", `j=$(hyprctl getoption decoration:blur:enabled -j 2>/dev/null); case "$j" in *'"bool": true'*) b=1 ;; *'"bool": false'*) b=0 ;; *) b= ;; esac; [ -f "$1" ] && o=yes || o=no; echo "$b $o"`, "sh", root.blurMarker]

        stdout: StdioCollector {
            onStreamFinished: {
                const [b, ours] = text.trim().split(" ");
                const plan = b === "" || b === undefined ? "none" : root.blurPlan(root.active, b === "1", ours === "yes");
                if (plan === "none") {
                    root.blurDone();
                    return;
                }
                turner.on = plan === "on";
                turner.running = true;
            }
        }
    }

    Process {
        id: turner

        property bool on: true

        command: ["sh", "-c", `m="$1"; if [ "$2" = on ]; then hyprctl eval 'hl.config({ decoration = { blur = { enabled = true } } })' && rm -f "$m"; else hyprctl eval 'hl.config({ decoration = { blur = { enabled = false } } })' && : > "$m" && { setsid sh -c 'while kill -0 "$1" 2>/dev/null; do sleep 2; done; [ -f "$2" ] && hyprctl eval "hl.config({ decoration = { blur = { enabled = true } } })" && rm -f "$2"' sh "$3" "$m" > /dev/null 2>&1 & }; fi`, "sh", root.blurMarker, turner.on ? "on" : "off", String(Quickshell.processId)]
        onExited: root.blurDone()
    }

    IpcHandler {
        function force(mode: string): string {
            if (mode === "on" || mode === "off" || mode === "auto")
                root.forced = mode;
            return root.forced + " " + (root.active ? "calm" : "animated");
        }

        function state(): string {
            return root.forced + " " + (root.active ? "calm" : "animated") + " " + Math.round((root.device?.percentage ?? 1) * 100) + "% below=" + Settings.powerSaveBelow + " hot=" + Settings.powerSaveHot + " temp=" + (Number.isNaN(root.temp) ? "n/a" : Math.round(root.temp)) + " slide=" + Theme.duration.expressiveDefaultSpatial + " fade=" + Theme.duration.expressiveDefaultEffects + " blur=" + Theme.motionBlur;
        }

        target: "powersave"
    }
}
