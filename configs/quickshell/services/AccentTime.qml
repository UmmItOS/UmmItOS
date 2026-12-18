pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property var seconds: ({})
    property bool loaded: false
    readonly property bool counting: loaded && !Lock.locked
    readonly property var ranked: Object.keys(seconds).sort((a, b) => seconds[b] - seconds[a])

    property string current: ""
    property real since: 0

    function spoken(s: real): string {
        const minutes = Math.floor(s / 60), hours = Math.floor(minutes / 60), days = Math.floor(hours / 24);
        if (days > 0)
            return hours % 24 > 0 ? I18n.t("%1d %2h").arg(days).arg(hours % 24) : I18n.t("%1d").arg(days);
        if (hours > 0)
            return minutes % 60 > 0 ? I18n.t("%1h %2m").arg(hours).arg(minutes % 60) : I18n.t("%1h").arg(hours);
        return I18n.t("%1m").arg(Math.max(1, minutes));
    }

    function credit(): void {
        const now = Date.now();
        if (current !== "" && since > 0) {
            const elapsed = Math.min(now - since, Theme.duration.accentTick * 2) / 1000;
            const next = Object.assign({}, seconds);
            next[current] = (next[current] ?? 0) + elapsed;
            seconds = next;
            file.setText(JSON.stringify(next));
        }
        current = counting ? Theme.accent.toString() : "";
        since = counting ? now : 0;
    }

    onCountingChanged: credit()

    Connections {
        function onAccentChanged(): void {
            if (root.counting)
                root.credit();
        }

        target: Theme
    }

    Timer {
        onTriggered: root.credit()

        running: root.counting
        repeat: true
        interval: Theme.duration.accentTick
    }

    FileView {
        id: file

        onLoaded: {
            let saved;
            try {
                saved = JSON.parse(text());
            } catch (e) {
                return;
            }
            if (!saved || typeof saved !== "object" || Array.isArray(saved))
                return;
            const clean = {};
            for (const k of Object.keys(saved))
                if (/^#[0-9a-f]{6}([0-9a-f]{2})?$/.test(k) && Number.isFinite(saved[k]) && saved[k] > 0)
                    clean[k] = saved[k];
            root.seconds = clean;
            root.loaded = true;
        }

        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound)
                root.loaded = true;
        }

        path: Quickshell.statePath("accent-time.json")
        printErrors: false
        blockWrites: false
    }
}
