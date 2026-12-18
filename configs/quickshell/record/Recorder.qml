pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property bool open: false
    property bool system: true
    property bool mic: false
    property int count: 0
    readonly property bool counting: count > 0
    property bool recording: false
    property real since: 0
    readonly property bool busy: counting || begin.running || starting || recording
    property bool starting: false

    function start(): void {
        if (!open || busy)
            return;
        choiceFile.setText(JSON.stringify({
            system: root.system,
            mic: root.mic
        }));
        count = Theme.record.countdown;
        Sounds.play("record-tick");
        tick.restart();
    }

    function elapsed(now: date): string {
        const s = Math.max(0, Math.floor((now.getTime() - root.since) / 1000));
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, sec = s % 60;
        const two = n => String(n).padStart(2, "0");
        return (h > 0 ? h + ":" + two(m) : m) + ":" + two(sec);
    }

    function stop(): void {
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/script/misc/screen-record.sh"]);
    }

    function cancel(): void {
        tick.stop();
        begin.stop();
        count = 0;
        open = false;
    }

    Timer {
        id: tick

        onTriggered: {
            if (root.count > 1) {
                root.count--;
                Sounds.play("record-tick");
                return;
            }
            tick.stop();
            root.count = 0;
            root.open = false;
            begin.restart();
        }

        interval: 1000
        repeat: true
    }

    Timer {
        id: begin

        onTriggered: {
            root.starting = true;
            startLimit.restart();
            Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/script/misc/screen-record.sh", "start", root.system ? "1" : "0", root.mic ? "1" : "0"]);
        }

        interval: Theme.duration.expressiveDefaultSpatial + Theme.duration.small
    }

    Timer {
        id: startLimit

        onTriggered: root.starting = false

        interval: Theme.duration.recordStart
    }

    Process {
        running: true
        command: ["sh", "-c", 'kill -0 "$(cat "$XDG_RUNTIME_DIR/screen-record/pid")" 2>/dev/null && stat -c %Y "$XDG_RUNTIME_DIR/screen-record/path"']

        stdout: StdioCollector {
            onStreamFinished: {
                const seconds = Number(text.trim());
                if (seconds > 0) {
                    root.since = seconds * 1000;
                    root.recording = true;
                }
            }
        }
    }

    FileView {
        id: choiceFile

        onLoaded: {
            try {
                const saved = JSON.parse(text());
                root.system = saved.system ?? true;
                root.mic = saved.mic ?? false;
            } catch (e) {}
        }

        path: Quickshell.statePath("record.json")
        printErrors: false
        blockWrites: false
    }

    IpcHandler {
        function open(): void {
            if (!root.busy)
                root.open = true;
        }

        function started(): void {
            root.cancel();
            root.since = Date.now();
            root.starting = false;
            root.recording = true;
        }

        function idle(): void {
            root.recording = false;
        }

        function stopped(): void {
            root.starting = false;
            root.recording = false;
        }

        function close(): void {
            root.cancel();
        }

        target: "record"
    }
}
