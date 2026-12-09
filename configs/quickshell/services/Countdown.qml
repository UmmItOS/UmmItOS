pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

// The things you typed in Settings (an exam, a deadline), and the countdown to each. One line each in countdown.conf: local time, a tab, the title.
Singleton {
    id: root

    // [{title, at}], soonest first; at is seconds since the epoch.
    property var list: []
    // In ms; moves on every tick, and everything below counts from it.
    property real now: Date.now()
    // Which of the upcoming ones the card shows, and the one it was last stepped to, so a passed item does not skip one.
    property int index: 0
    property var pin: null

    readonly property string file: (Quickshell.env("XDG_CONFIG_HOME") || Settings.home + "/.config") + "/ummitos/countdown.conf"
    readonly property var upcoming: root.list.filter(e => e.at * 1000 > root.now)
    readonly property int shown: {
        const at = root.pin ? root.upcoming.findIndex(e => e.at === root.pin.at && e.title === root.pin.title) : -1;
        return at >= 0 ? at : Math.min(root.index, Math.max(0, root.upcoming.length - 1));
    }
    readonly property var current: root.upcoming[root.shown] ?? null

    // The entries in `text`, soonest first; a line that is not "YYYY-MM-DDTHH:MM<TAB>title" is left out.
    function parse(text: string): var {
        const out = [];
        for (const line of text.split("\n")) {
            const m = line.match(/^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)\t(.+)$/);
            if (!m)
                continue;
            const at = root.seconds(Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4]), Number(m[5]));
            if (!isNaN(at) && m[6].trim() !== "")
                out.push({
                    title: m[6].trim(),
                    at: at
                });
        }
        return out.sort((a, b) => a.at - b.at);
    }

    // Local time to seconds, or NaN when the date is not real (a 31st of February would roll into March).
    function seconds(y: int, mo: int, d: int, h: int, mi: int): real {
        const date = new Date(y, mo - 1, d, h, mi);
        return date.getFullYear() === y && date.getMonth() === mo - 1 && date.getDate() === d && date.getHours() === h && date.getMinutes() === mi ? date.getTime() / 1000 : NaN;
    }

    function serialize(list: var): string {
        const two = n => String(n).padStart(2, "0");
        return list.map(e => {
            const d = new Date(e.at * 1000);
            return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) + "T" + two(d.getHours()) + ":" + two(d.getMinutes()) + "\t" + e.title;
        }).join("\n") + "\n";
    }

    // "10d 15h 38m", "15h 38m", "38m"; under a minute "<1m". `left` is in seconds.
    function format(left: real): string {
        const minutes = Math.floor(Math.max(0, left) / 60);
        const d = Math.floor(minutes / 1440), h = Math.floor(minutes / 60) % 24, m = minutes % 60;
        if (minutes < 1)
            return "<1m";
        return (d > 0 ? d + "d " : "") + (d > 0 || h > 0 ? h + "h " : "") + m + "m";
    }

    // Entries reaching a lead (s before the start) in (before, after] ms: one notice each, the nearest lead, none once begun.
    function crossed(items: var, before: real, after: real, leads: var): var {
        const out = [];
        for (const e of items) {
            const start = e.at * 1000;
            if (after >= start)
                continue;
            let hit = null;
            for (const lead of leads) {
                const t = start - lead * 1000;
                if (before < t && t <= after && (hit === null || lead < hit))
                    hit = lead;
            }
            if (hit !== null)
                out.push({
                    item: e,
                    lead: hit
                });
        }
        return out;
    }

    // The checked item for what was typed, or why not: {why: "", item} or {why: "<English text>"}; the page translates it.
    function read(title: string, when: string): var {
        const name = Array.from(title.replace(/[\t\r\n\u2028\u2029]+/g, " ").trim()).slice(0, Theme.countdown.titleMax).join("").trim();
        if (name === "")
            return {
                why: "Give it a name."
            };
        const m = when.trim().match(/^(\d{4})-(\d{1,2})-(\d{1,2})[ T](\d{1,2}):(\d\d)$/);
        const at = m ? root.seconds(Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4]), Number(m[5])) : NaN;
        if (isNaN(at))
            return {
                why: "Use a real date and time, written YYYY-MM-DD HH:MM."
            };
        if (at * 1000 <= Date.now())
            return {
                why: "That time has already passed."
            };
        return {
            why: "",
            item: {
                title: name,
                at: at
            }
        };
    }

    // "" when added, else the English text of what to fix.
    function add(title: string, when: string): string {
        const got = root.read(title, when);
        if (got.why === "")
            root.save(root.list.concat([got.item]).sort((a, b) => a.at - b.at));
        return got.why;
    }

    // Changes one item; "" when saved, else what to fix. The card keeps showing it if it was the one it showed.
    function edit(at: real, title: string, newTitle: string, when: string): string {
        const i = root.list.findIndex(e => e.at === at && e.title === title);
        if (i < 0)
            return "That one is gone.";
        const got = root.read(newTitle, when);
        if (got.why !== "")
            return got.why;
        if (root.pin && root.pin.at === at && root.pin.title === title)
            root.pin = got.item;
        root.save(root.list.map((e, j) => j === i ? got.item : e).sort((a, b) => a.at - b.at));
        return "";
    }

    // The local time as the Date and time field writes it, "YYYY-MM-DD HH:MM".
    function input(at: real): string {
        const d = new Date(at * 1000);
        const two = n => String(n).padStart(2, "0");
        return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) + " " + two(d.getHours()) + ":" + two(d.getMinutes());
    }

    // The date and time for a person, in their language.
    function stamp(at: real): string {
        return new Date(at * 1000).toLocaleString(I18n.locale, I18n.t("ddd d MMM yyyy, HH:mm"));
    }

    function remove(at: real, title: string): void {
        const i = root.list.findIndex(e => e.at === at && e.title === title);
        if (i >= 0)
            root.save(root.list.filter((_, j) => j !== i));
    }

    // The card's arrows: -1 or +1, around the ends.
    function step(by: int): void {
        const n = root.upcoming.length;
        if (n === 0)
            return;
        root.index = (root.shown + by + n) % n;
        root.pin = root.upcoming[root.index];
    }

    function save(list: var): void {
        root.list = list;
        store.setText(root.serialize(list));
    }

    function notify(hit: var): void {
        const lead = hit.lead;
        const summary = lead >= 86400 ? I18n.t("In 1 day") : lead >= 3600 ? I18n.t("In 1 hour") : I18n.t("In 10 minutes");
        const when = new Date(hit.item.at * 1000).toLocaleString(I18n.locale, "HH:mm");
        Notifs.say("Countdown", summary, hit.item.title + " · " + when, lead < 3600 ? "critical" : "normal");
    }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", root.file.replace(/\/[^/]*$/, "")])

    // Moves the clock, and says what was crossed since the last tick (none at start, so a reload does not repeat a notice).
    Timer {
        property real last: Date.now()

        onTriggered: {
            const after = Date.now();
            for (const hit of root.crossed(root.upcoming, last, after, Theme.countdown.leads))
                root.notify(hit);
            last = after;
            root.now = after;
        }

        running: true
        repeat: true
        interval: Theme.countdown.tick
    }

    FileView {
        id: store

        onLoaded: root.list = root.parse(text()).filter(e => e.at * 1000 > Date.now())

        path: root.file
        printErrors: false
    }
}
