pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

// Claude Code's 5-hour and weekly usage for the desktop card, read from what its status line recorded; nothing here goes online.
Singleton {
    id: root

    property var rows: []
    property bool open: false
    // Why the status line could not be set up, in English; shown through I18n.t.
    property string problem: ""
    // When the files were last read, in ms.
    property real now: Date.now()
    readonly property var usage: root.view(root.rows, Math.floor(root.now / 1000))
    readonly property string db: (Quickshell.env("XDG_STATE_HOME") || Settings.home + "/.local/state") + "/ummitos/claude-usage.db"

    // The newest reading per window. Past its reset time a window is estimated to be at 0.
    function view(rows: var, now: real): var {
        const out = {
            five: null,
            week: null
        };
        const newest = {};
        for (const r of rows) {
            if (r === null || (r.win !== "five" && r.win !== "week"))
                continue;
            if (!Number.isFinite(r.pct) || r.pct < 0 || !Number.isFinite(r.resets) || !Number.isFinite(r.at) || r.at > now + 60)
                continue;
            if (!newest[r.win] || r.at >= newest[r.win].at)
                newest[r.win] = r;
        }
        for (const win in newest) {
            const r = newest[win];
            const reset = now >= r.resets;
            out[win] = {
                pct: reset ? 0 : Math.min(r.pct, 100),
                resets: r.resets,
                at: r.at,
                reset: reset
            };
        }
        return out;
    }

    function read(): void {
        if (!reader.running)
            reader.running = true;
    }

    // Puts our status line into Claude Code's settings, or takes it out.
    function setup(on: bool): void {
        installer.wanted = on;
        if (!installer.running)
            installer.apply();
    }

    function forget(): void {
        root.rows = [];
    }

    Component.onCompleted: {
        if (Settings.claudeShow)
            root.setup(true);
    }

    Process {
        id: reader

        // A failed read prints nothing, so the card keeps what it had.
        command: ["bash", "-c", 'rows=; if [[ -f $1 ]]; then rows=$(sqlite3 -readonly -cmd ".timeout 2000" -json "$1" "select win, pct, resets, at from reading order by at, rowid") || exit; fi; pgrep -x claude > /dev/null && echo open || echo closed; printf %s "$rows"', "bash", root.db]

        stdout: StdioCollector {
            onStreamFinished: {
                const cut = text.indexOf("\n");
                if (cut < 0)
                    return;
                root.open = text.slice(0, cut) === "open";
                root.now = Date.now();
                try {
                    root.rows = JSON.parse(text.slice(cut + 1).trim() || "[]");
                } catch (e) {
                    console.warn("claude usage: unreadable rows");
                }
            }
        }
    }

    Process {
        id: installer

        property bool wanted: false
        property bool applied: false

        function apply(): void {
            applied = wanted;
            command = ["sh", "-c", 'd=$(readlink -f "$1"); for s in "$d/../../script/misc/claude-statusline.sh" "$HOME/script/misc/claude-statusline.sh"; do [ -x "$s" ] && exec "$s" "$2"; done; exit 127', "sh", Quickshell.shellDir, applied ? "--install" : "--uninstall"];
            running = true;
        }

        onExited: code => {
            root.problem = code === 0 || !applied ? "" : code === 3 ? "Claude Code already has a status line, so it was left alone." : code === 4 ? "Claude Code is not set up on this machine." : code === 5 ? "Claude Code's settings file could not be read." : "Could not change Claude Code's settings.";
            if (wanted !== applied)
                apply();
        }
    }

    Connections {
        target: Settings

        function onClaudeShowChanged(): void {
            root.setup(Settings.claudeShow);
        }
    }

    Timer {
        interval: Theme.claude.tick
        running: Settings.claudeShow
        repeat: true
        triggeredOnStart: true
        onTriggered: root.read()
    }
}
