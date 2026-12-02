pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

// Claude Code's 5-hour and weekly usage for the desktop card, read from what its status line recorded; nothing here goes online, runs claude or polls: it reads when the status line writes.
Singleton {
    id: root

    property var rows: []
    // Claude Code is on this machine; without it nothing is read or changed. Unknown until `detected`.
    property bool available: false
    property bool detected: false
    // Why the status line could not be set up, in English; shown through I18n.t.
    property string problem: ""
    // The time the card counts from, in ms.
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
    function face(detected: bool, available: bool, plain: real, problem: string, latest: real): string {
        if (!detected)
            return "wait";
        if (!available)
            return "absent";
        // The newest reply came without limits: this login has none. Newer numbers outweigh it.
        if (plain > 0 && plain >= latest)
            return "other";
        if (problem !== "")
            return "problem";
        return latest === 0 ? "empty" : "numbers";
    }

    // When the newest reply without limits arrived, or 0.
    function noneAt(rows: var, now: real): real {
        let at = 0;
        for (const r of rows) {
            if (r !== null && r.win === "none" && Number.isFinite(r.at) && r.at <= now + 60)
                at = Math.max(at, r.at);
        }
        return at;
    }

    function read(): void {
        root.now = Date.now();
        // A write during a read is read again after it.
        if (reader.running)
            reader.again = true;
        else
            reader.running = true;
    }

    function detect(): void {
        if (!detector.running)
            detector.running = true;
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
        if (Settings.claudeShow) {
            root.setup(true);
            root.detect();
            root.read();
        }
    }

    Process {
        id: reader

        property bool again: false

        // A failed read prints nothing, so the card keeps what it had.
        command: ["bash", "-c", '[[ -f $1 ]] || { echo "[]"; exit; }; rows=$(sqlite3 -readonly -cmd ".timeout 2000" -json "$1" "select win, pct, resets, at from reading order by at, rowid") || exit; printf %s "${rows:-[]}"', "bash", root.db]

        stdout: StdioCollector {
            onStreamFinished: {
                if (text === "")
                    return;
                try {
                    root.rows = JSON.parse(text);
                } catch (e) {
                    console.warn("claude usage: unreadable rows");
                }
            }
        }

        onExited: {
            if (again) {
                again = false;
                running = true;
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
            else if (applied)
                // The folder may be new: watch it from here.
                watcher.reload();
        }
    }

    Connections {
        target: Settings

        function onClaudeShowChanged(): void {
            root.setup(Settings.claudeShow);
            if (Settings.claudeShow) {
                root.detect();
                root.read();
            }
        }
    }

    FileView {
        id: watcher

        path: Settings.claudeShow ? root.db : ""
        watchChanges: true
        printErrors: false
        onFileChanged: {
            reload();
            root.read();
        }
    }

    // In the shell itself: moves the countdown on, starting nothing.
    Timer {
        interval: Theme.claude.tick
        running: Settings.claudeShow
        repeat: true
        onTriggered: root.now = Date.now()
    }
}
