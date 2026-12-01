pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

// The DeepSeek account balance for the desktop card, read again every few minutes while the card shows.
Singleton {
    id: root

    // Every currency of the last good answer; a later failure keeps them.
    property var entries: []
    // A key file is there and not empty; the key itself is never held here.
    property bool keySaved: false
    // Whether the balance covers API calls, as the service says.
    property bool usable: true
    property bool failed: false
    // No key file, or an empty one.
    property bool noKey: false
    // Every reading kept for the graph, oldest first: [seconds, currency, amount]. A restart reads the file again.
    property var history: []
    property bool loaded: false

    // The chosen currency's entry, else whichever the account has.
    readonly property var info: entries.find(e => e.currency === Settings.deepseekCurrency) ?? entries[0] ?? null
    readonly property bool ready: info !== null
    // The account has no balance in the chosen currency, so the card shows another.
    readonly property bool otherCurrency: ready && info.currency !== Settings.deepseekCurrency
    readonly property string total: info?.total_balance ?? ""
    readonly property string granted: info?.granted_balance ?? ""
    readonly property string toppedUp: info?.topped_up_balance ?? ""
    readonly property string currency: info?.currency ?? ""
    readonly property string symbol: currency === "CNY" ? "¥" : currency === "USD" ? "$" : currency + " "
    // When the last reading came in, in ms: what the graph and "used today" measure their days from.
    property real stamp: Date.now()
    // The shown currency's readings of the last week, as {t, v}, oldest first.
    readonly property var series: root.history.filter(s => s[1] === root.currency && s[0] > root.stamp / 1000 - Theme.deepseek.days * 86400).map(s => ({
                t: s[0],
                v: s[2]
            }))
    // What fell since midnight: a top-up is not counted, and an expiring grant is.
    readonly property real usedToday: root.spent(root.series, new Date(root.stamp).setHours(0, 0, 0, 0) / 1000)
    readonly property string historyFile: (Quickshell.env("XDG_STATE_HOME") || Settings.home + "/.local/state") + "/ummitos/deepseek-balance.json"
    readonly property string keyFile: (Quickshell.env("XDG_CONFIG_HOME") || Settings.home + "/.config") + "/ummitos/deepseek.key"

    // The net falls between readings after `since`, from the last reading before it; a top-up between two readings hides some use.
    function spent(series: var, since: real): real {
        let before = null, used = 0;
        for (const s of series) {
            if (s.t >= since && before !== null && before.v > s.v)
                used += before.v - s.v;
            before = s;
        }
        return used;
    }

    // The history plus `infos` (kept if changed or `every` s old, none older than `keep` s), or null when nothing changed.
    function merged(history: var, infos: var, now: real, keep: real, every: real): var {
        // A reading from the future (a clock that was set back) would block new ones, so it goes too.
        const next = history.filter(s => s[0] > now - keep && s[0] <= now);
        let changed = next.length !== history.length;
        for (const e of infos) {
            const v = /^\d+(\.\d+)?$/.test(String(e.total_balance)) ? Number(e.total_balance) : NaN;
            if (!/^[A-Z]{3}$/.test(e.currency) || !isFinite(v))
                continue;
            let last = null;
            for (let i = next.length - 1; i >= 0 && last === null; i--) {
                if (next[i][1] === e.currency)
                    last = next[i];
            }
            if (last === null || last[2] !== v || now - last[0] >= every) {
                next.push([now, e.currency, v]);
                changed = true;
            }
        }
        return changed ? next : null;
    }

    // Before a wipe: empties the readings without saving; the wipe removes the file.
    function forget(): void {
        root.history = [];
    }

    // A new or removed key can be another account, whose balance would show as a drop: start the graph again.
    function dropHistory(): void {
        root.history = [];
        Quickshell.execDetached(["rm", "-f", root.historyFile]);
    }

    function refresh(): void {
        // The first reading waits for the old ones, so it is not added twice.
        if (!root.loaded || !Settings.deepseekShow || fetch.running)
            return;
        fetch.running = true;
    }

    // The one place a key enters: only the characters a key has, so nothing else reaches curl's config line.
    function setKey(key: string): bool {
        const k = key.trim();
        if (!/^[A-Za-z0-9._-]{8,200}$/.test(k))
            return false;
        root.dropHistory();
        writer.key = k;
        writer.stdinEnabled = true;
        writer.running = true;
        return true;
    }

    function clearKey(): void {
        Quickshell.execDetached(["rm", "-f", root.keyFile]);
        root.dropHistory();
        root.entries = [];
        root.noKey = true;
        root.failed = false;
        root.keySaved = false;
    }

    Component.onCompleted: probe.running = true

    Process {
        id: probe

        onExited: code => root.keySaved = code === 0

        command: ["test", "-s", root.keyFile]
    }

    FileView {
        id: store

        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (Array.isArray(parsed.samples))
                    root.history = parsed.samples.filter(s => Array.isArray(s) && s.length === 3 && Number.isFinite(s[0]) && /^[A-Z]{3}$/.test(s[1]) && Number.isFinite(s[2]) && s[2] >= 0).sort((a, b) => a[0] - b[0]);
            } catch (e) {}
            root.loaded = true;
            root.refresh();
        }
        onLoadFailed: {
            root.loaded = true;
            root.refresh();
        }

        path: root.historyFile
        printErrors: false
    }

    // Written through stdin and readable by this user only, like the key; a write that arrives meanwhile follows when this one ends.
    Process {
        id: saver

        property string text
        property string queued

        function save(json: string): void {
            if (running) {
                queued = json;
                return;
            }
            text = json;
            stdinEnabled = true;
            running = true;
        }

        onStarted: {
            write(text + "\n");
            text = "";
            stdinEnabled = false;
        }

        onExited: if (queued !== "") {
            const next = queued;
            queued = "";
            save(next);
        }

        command: ["sh", "-c", 'umask 077; mkdir -p "${1%/*}"; cat > "$1" && chmod 600 "$1"', "sh", root.historyFile]
        stdinEnabled: true
    }

    // Written through stdin so no process list shows the key, and readable by this user only.
    Process {
        id: writer

        property string key

        onStarted: {
            write(key + "\n");
            key = "";
            stdinEnabled = false;
        }

        onExited: {
            probe.running = true;
            root.refresh();
        }

        command: ["sh", "-c", 'umask 077; mkdir -p "${1%/*}"; cat > "$1" && chmod 600 "$1"', "sh", root.keyFile]
        stdinEnabled: true
    }

    Process {
        id: fetch

        // 3: no key file; 22: the service said no (a wrong key); anything else: no network yet, tried again soon.
        onExited: code => {
            if (code === 0)
                return;
            root.noKey = code === 3;
            root.failed = code !== 3;
            // Without a key an old balance would only mislead.
            if (code === 3)
                root.entries = [];
            if (code !== 3 && code !== 22)
                retry.restart();
        }

        // The key goes to curl through a pipe, so no process list shows it.
        command: ["sh", "-c", 'f="$1"; [ -s "$f" ] || exit 3; printf "header = \\042Authorization: Bearer %s\\042\\n" "$(tr -d "[:space:]" < "$f")" | curl -sf --max-time 15 -K - "$2"', "sh", root.keyFile, "https://api.deepseek.com/user/balance"]

        stdout: StdioCollector {
            // A failed read keeps the last balance rather than blanking the card.
            onStreamFinished: {
                if (text.trim() === "")
                    return;
                try {
                    const answer = JSON.parse(text);
                    if (!Array.isArray(answer.balance_infos) || answer.balance_infos.length === 0)
                        throw new Error("no balance");
                    const next = root.merged(root.history, answer.balance_infos, Math.floor(Date.now() / 1000), Theme.deepseek.days * 86400, Theme.deepseek.keepEvery);
                    if (next !== null) {
                        root.history = next;
                        saver.save(JSON.stringify({
                            samples: next
                        }));
                    }
                    root.stamp = Date.now();
                    root.entries = answer.balance_infos;
                    root.usable = answer.is_available !== false;
                    root.failed = false;
                    root.noKey = false;
                } catch (e) {
                    root.failed = true;
                }
            }
        }
    }

    // Timers stop while the laptop sleeps, so waking would show an old balance.
    Connections {
        function onWoke(): void {
            root.refresh();
        }

        target: Wake
    }

    Timer {
        id: retry

        onTriggered: root.refresh()

        interval: Theme.duration.weatherRetry
    }

    // Switching the card on reads at once.
    Timer {
        onTriggered: root.refresh()

        running: Settings.deepseekShow
        repeat: true
        triggeredOnStart: true
        interval: Settings.deepseekSeconds * 1000
    }

    IpcHandler {

        function refresh(): void {
            root.refresh();
        }

        target: "deepseek"
    }
}
