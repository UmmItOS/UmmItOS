pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import ".."

// Power saving: on a low battery that is not charging, or when the machine is hot (Settings → Misc). Theme.powerSaving turns the animations, the frame counter and the spectrum off; here also Hyprland's blur, and back on afterwards.
Scope {
    id: root

    // "auto" follows the battery; "on" and "off" are set by `ipc call powersave force`.
    property string forced: "auto"
    // What the battery alone says, and what the temperature says.
    property bool low: false
    property bool hot: false
    // Hottest reading of the CPU and the GPU, in degrees C; NaN until there is one.
    property real temp: NaN
    property var sensors: []
    property var readings: ({})
    readonly property bool active: root.forced === "on" ? true : root.forced === "off" ? false : (root.low || root.hot)
    // A blur change waits for the one in progress, then looks again.
    property bool blurBusy: false
    property bool blurAgain: false
    readonly property string blurMarker: Quickshell.env("XDG_RUNTIME_DIR") + "/ummitos-blur-off-" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")
    readonly property var device: UPower.displayDevice
    // Desktops report no laptop battery, so nothing ever turns on there.
    readonly property bool present: (root.device?.isLaptopBattery ?? false) && (root.device?.isPresent ?? false)

    // In below the limit on battery; out again a few points above it, so a level that hovers does not flicker.
    function decide(present: bool, onBattery: bool, pct: real, limit: real, was: bool): bool {
        if (!present || !onBattery || limit <= 0)
            return false;
        const percent = Math.round(pct * 100);
        if (percent < limit)
            return true;
        return percent >= limit + Theme.powerSave.margin ? false : was;
    }

    // In at the limit, out again below it by `cooldown`, so a temperature that hovers does not flicker.
    function decideHot(temp: real, limit: real, was: bool): bool {
        if (limit <= 0 || Number.isNaN(temp))
            return false;
        if (temp >= limit)
            return true;
        return temp <= limit - Theme.powerSave.cooldown ? false : was;
    }

    // What to do to Hyprland's blur: only ever undo what we did, so a blur the user switched off stays off.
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
        // A blur left off by a shell that died is put back, or kept off if we are saving.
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

    // The sensors that matter: the processor's and the graphics chip's.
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

    // Only while the heat option is on; plain file reads, no process.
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

    // Reads the blur and whether we turned it off, then does what blurPlan says.
    Process {
        id: probe

        command: ["sh", "-c", `j=$(hyprctl getoption decoration:blur:enabled -j 2>/dev/null); case "$j" in *'"bool": true'*) b=1 ;; *'"bool": false'*) b=0 ;; *) b= ;; esac; [ -f "$1" ] && o=yes || o=no; echo "$b $o"`, "sh", root.blurMarker]

        stdout: StdioCollector {
            onStreamFinished: {
                const [b, ours] = text.trim().split(" ");
                // No answer from Hyprland: leave the blur as it is.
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

    // Turning it off leaves a marker and a watchdog that puts it back if this shell dies first.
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
