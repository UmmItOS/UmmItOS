pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property var groups: []
    property bool available: true
    property bool detected: false
    property bool failed: false
    property real stamp: 0
    property real now: Date.now()

    function parse(text: string): var {
        let answer;
        try {
            answer = JSON.parse(text);
        } catch (e) {
            return null;
        }
        const list = answer?.status === "SUCCESS" ? answer.command?.data?.groups : null;
        if (!Array.isArray(list))
            return null;
        const out = [];
        for (const group of list) {
            const entry = {
                name: String(group?.name ?? ""),
                five: null,
                week: null
            };
            for (const bucket of Array.isArray(group?.buckets) ? group.buckets : []) {
                const win = bucket?.window === "5h" ? "five" : bucket?.window === "weekly" ? "week" : "";
                // protobuf omits a zero, so no fraction means nothing is left
                const left = bucket?.remaining_fraction ?? 0;
                if (win !== "" && Number.isFinite(left))
                    entry[win] = {
                        pct: 100 * (1 - Math.max(0, Math.min(left, 1))),
                        resets: Math.floor(Date.parse(bucket.reset_time ?? "") / 1000) || 0
                    };
            }
            if (entry.five !== null || entry.week !== null)
                out.push(entry);
        }
        return out.length > 0 ? out : null;
    }

    function view(entry: var, now: real): var {
        if (entry === null)
            return null;
        const reset = entry.resets > 0 && now >= entry.resets;
        return {
            pct: reset ? 0 : entry.pct,
            resets: entry.resets,
            reset: reset
        };
    }

    function refresh(): void {
        root.now = Date.now();
        if (Settings.agyShow && !fetch.running)
            fetch.running = true;
    }

    Process {
        id: fetch

        command: ["sh", "-c", 'PATH="$PATH:$HOME/.local/bin"; command -v agy > /dev/null || { echo absent; exit; }; exec timeout 60 agy --log-file /dev/null usage --json']

        stdout: StdioCollector {
            onStreamFinished: {
                const next = root.parse(text);
                root.available = text.trim() !== "absent";
                root.detected = true;
                root.failed = root.available && next === null;
                if (next !== null) {
                    root.groups = next;
                    root.stamp = Date.now();
                }
            }
        }
    }

    Connections {
        function onWoke(): void {
            root.refresh();
        }

        target: Wake
    }

    Timer {
        onTriggered: root.refresh()

        running: Settings.agyShow && !Lock.locked
        repeat: true
        triggeredOnStart: true
        interval: Theme.usage.poll
    }

    Timer {
        onTriggered: root.now = Date.now()

        running: Settings.agyShow && !Lock.locked
        repeat: true
        interval: Theme.usage.tick
    }
}
