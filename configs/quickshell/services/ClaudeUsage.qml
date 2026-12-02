pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

// Claude Code's 5-hour and weekly usage for the desktop card, read from what its status line recorded; nothing here goes online (the sign-in check runs with no network).
Singleton {
    id: root

    property var rows: []
    property bool open: false
    // Claude Code is on this machine; without it nothing is read or changed. Unknown until `detected`.
    property bool available: false
    property bool detected: false
    // "ok", "out", "other" or "unknown" from the last sign-in check, and when it was asked, in seconds.
    property string auth: ""
    property real authAt: 0
    // Why the status line could not be set up, in English; shown through I18n.t.
    property string problem: ""
    // When the files were last read, in ms.
    property real now: Date.now()
    readonly property var usage: root.view(root.rows, Math.floor(root.now / 1000))
    readonly property string db: (Quickshell.env("XDG_STATE_HOME") || Settings.home + "/.local/state") + "/ummitos/claude-usage.db"

    // The latest window of each kind. Usage cannot fall inside one, so the highest number is the true one.
    function view(rows: var, now: real): var {
        const out = {
            five: null,
            week: null
        };
        for (const r of rows) {
            if (r === null || (r.win !== "five" && r.win !== "week"))
                continue;
            if (!Number.isFinite(r.pct) || r.pct < 0 || !Number.isFinite(r.resets) || !Number.isFinite(r.at) || r.at > now + 60)
                continue;
            const best = out[r.win];
            if (best === null || r.resets > best.resets)
                out[r.win] = {
                    pct: r.pct,
                    resets: r.resets,
                    at: r.at
                };
            else if (r.resets === best.resets) {
                best.pct = Math.max(best.pct, r.pct);
                best.at = Math.max(best.at, r.at);
            }
        }
        for (const win in out) {
            const w = out[win];
            if (w === null)
                continue;
            const reset = now >= w.resets;
            out[win] = {
                pct: reset ? 0 : Math.min(w.pct, 100),
                resets: w.resets,
                at: w.at,
                reset: reset
            };
        }
        return out;
    }

    // What the card says; "wait" keeps it from claiming anything before the first look.
    function face(detected: bool, available: bool, auth: string, checkedAt: real, problem: string, latest: real): string {
        if (!detected)
            return "wait";
        if (!available)
            return "absent";
        // Numbers that arrived since the question was asked outweigh its answer.
        if ((auth === "out" || auth === "other") && latest <= checkedAt)
            return auth;
        if (problem !== "")
            return "problem";
        return latest === 0 ? "empty" : "numbers";
    }

    function read(): void {
        if (!reader.running)
            reader.running = true;
    }

    function detect(): void {
        if (!detector.running)
            detector.running = true;
    }

    // Asks who is signed in: only while Claude Code is open, and at most once per gap.
    function ask(): void {
        const now = Math.floor(Date.now() / 1000);
        if (asker.running || !Settings.claudeShow || !root.available || !root.open || now - root.authAt < Theme.claude.authGap)
            return;
        root.authAt = now;
        asker.running = true;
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

    // Installed after the card was switched on: set it up now.
    onAvailableChanged: {
        if (available && Settings.claudeShow) {
            root.setup(true);
            root.ask();
        }
    }
    // Claude Code opening or closing is the only thing that makes the card look again.
    onOpenChanged: {
        if (!Settings.claudeShow)
            return;
        root.detect();
        if (open && root.problem !== "")
            root.setup(true);
        root.ask();
    }
    Component.onCompleted: {
        if (Settings.claudeShow) {
            root.setup(true);
            root.detect();
        }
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
                // The sign-in check is a claude process too.
                if (!asker.running)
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
        id: detector

        command: ["sh", "-c", 'd=$(readlink -f "$1"); for s in "$d/../../script/misc/claude-statusline.sh" "$HOME/script/misc/claude-statusline.sh"; do [ -x "$s" ] && exec "$s" --check; done; exit 127', "sh", Quickshell.shellDir]

        onExited: code => {
            root.available = code === 0;
            root.detected = true;
        }
    }

    Process {
        id: asker

        command: ["sh", "-c", 'd=$(readlink -f "$1"); for s in "$d/../../script/misc/claude-statusline.sh" "$HOME/script/misc/claude-statusline.sh"; do [ -x "$s" ] && exec "$s" --auth; done; exit 127', "sh", Quickshell.shellDir]

        stdout: StdioCollector {
            onStreamFinished: root.auth = text.trim()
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
            if (Settings.claudeShow) {
                root.detect();
                root.ask();
            }
        }
    }

    // Off, nothing runs. On, each tick only lists processes and reads the local file.
    Timer {
        interval: Theme.claude.tick
        running: Settings.claudeShow
        repeat: true
        triggeredOnStart: true
        onTriggered: root.read()
    }
}
