import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import ".."

// Turns the shell's animations off on a low battery that is not charging (Settings → Misc), through Theme.powerSaving.
Scope {
    id: root

    // "auto" follows the battery; "on" and "off" are set by `ipc call powersave force`.
    property string forced: "auto"
    // What the battery alone says.
    property bool low: false
    readonly property bool active: root.forced === "on" ? true : root.forced === "off" ? false : root.low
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

    function refresh(): void {
        root.low = root.decide(root.present, UPower.onBattery, root.device?.percentage ?? 1, Settings.powerSaveBelow, root.low);
    }

    Component.onCompleted: root.refresh()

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
    }

    IpcHandler {
        function force(mode: string): string {
            if (mode === "on" || mode === "off" || mode === "auto")
                root.forced = mode;
            return root.forced + " " + (root.active ? "calm" : "animated");
        }

        function state(): string {
            return root.forced + " " + (root.active ? "calm" : "animated") + " " + Math.round((root.device?.percentage ?? 1) * 100) + "% below=" + Settings.powerSaveBelow + " slide=" + Theme.duration.expressiveDefaultSpatial + " fade=" + Theme.duration.expressiveDefaultEffects + " blur=" + Theme.motionBlur;
        }

        target: "powersave"
    }
}
