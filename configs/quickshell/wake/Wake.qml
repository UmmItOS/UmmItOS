pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property real dark: 0
    readonly property real progress: 1 - dark
    readonly property real draw: beat(0, Theme.wake.drawEnd)
    readonly property real open: beat(Theme.wake.openStart, 1)
    readonly property real haze: 1 - beat(Theme.wake.hazeStart, 1)

    readonly property string shotDir: Quickshell.env("XDG_RUNTIME_DIR") + "/ummitos-wake"
    property int shot: 0

    property bool pending: false

    signal woke

    function beat(from: real, to: real): real {
        return Math.min(1, Math.max(0, (progress - from) / (to - from)));
    }

    function shotOf(screenName: string): string {
        return "file://" + shotDir + "/" + screenName + ".ppm?" + shot;
    }

    // Lua that puts the pointer where `hyprctl cursorpos` says it is; nothing for text that is not a position.
    function nudge(where: string): string {
        const m = /^\s*(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)\s*$/.exec(where);
        return m ? `hl.dispatch(hl.dsp.cursor.move({ x = ${Math.round(m[1])}, y = ${Math.round(m[2])} }))` : "";
    }

    function hold(): void {
        safety.restart();
        pending = false;
        if (fade.running) {
            fade.stop();
            dark = 1;
            return;
        }
        if (dark > 0 || capture.running)
            return;
        capture.command = ["sh", "-c", 'd="$1"; shift; mkdir -p -m 700 "$d"; for o; do grim -t ppm -o "$o" "$d/$o.ppm" & done; wait', "sh", shotDir, ...Quickshell.screens.map(s => s.name)];
        capture.running = true;
    }

    function play(): void {
        safety.stop();
        if (capture.running) {
            pending = true;
            return;
        }
        open_();
    }

    function open_(): void {
        if (dark === 0)
            dark = 1;
        woke();
        fade.restart();
        settle.restart();
    }

    Process {
        id: capture

        onExited: code => {
            root.shot = code === 0 ? root.shot + 1 : 0;
            root.dark = 1;
            if (root.pending) {
                root.pending = false;
                root.open_();
            }
        }
    }

    Timer {
        id: safety

        onTriggered: root.play()

        interval: Theme.duration.wakeSafety
    }

    Timer {
        id: trial

        onTriggered: root.play()

        interval: Theme.duration.wakeTrial
    }

    // Hyprland leaves a cursor plane alone while its screen is off, so waking can show the old cursor beside the real one.
    Timer {
        id: settle

        onTriggered: where.running = true

        interval: Theme.duration.cursorSettle
    }

    Process {
        id: where

        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lua = root.nudge(text);
                if (lua !== "") {
                    put.command = ["hyprctl", "eval", lua];
                    put.running = true;
                }
            }
        }
    }

    Process {
        id: put
    }

    Process {
        id: forget

        command: ["rm", "-rf", root.shotDir]
    }

    NumberAnimation {
        id: fade

        onFinished: forget.running = true

        target: root
        property: "dark"
        to: 0
        duration: Theme.duration.wake
        easing.type: Easing.Linear
    }

    IpcHandler {
        function hold(): void {
            root.hold();
        }

        function play(): void {
            root.play();
        }

        function test(): void {
            root.hold();
            trial.restart();
        }

        target: "wake"
    }
}
