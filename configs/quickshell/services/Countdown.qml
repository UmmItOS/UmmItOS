pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property var list: []
    property real now: Date.now()
    property int index: 0
    property var pin: null

    readonly property string file: (Quickshell.env("XDG_CONFIG_HOME") || Settings.home + "/.config") + "/ummitos/countdown.conf"
    readonly property string icsPath: (Quickshell.env("XDG_DOWNLOAD_DIR") || Settings.home + "/Downloads") + "/ummitos-countdown.ics"
    readonly property var upcoming: root.list.filter(e => e.at * 1000 > root.now)
    readonly property int shown: {
        const at = root.pin ? root.upcoming.findIndex(e => e.at === root.pin.at && e.title === root.pin.title) : -1;
        return at >= 0 ? at : Math.min(root.index, Math.max(0, root.upcoming.length - 1));
    }
    readonly property var current: root.upcoming[root.shown] ?? null

    function parse(text: string): var {
        const out = [];
        for (const line of text.split("\n")) {
            const m = line.match(/^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)\t(.+)$/);
            if (!m)
                continue;
            const at = root.seconds(Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4]), Number(m[5]));
            const parts = m[6].split("\t");
            const title = parts[0].trim();
            if (!isNaN(at) && title !== "")
                out.push({
                    title: title,
                    venue: (parts[1] ?? "").trim(),
                    at: at
                });
        }
        return out.sort((a, b) => a.at - b.at);
    }

    function seconds(y: int, mo: int, d: int, h: int, mi: int, s = 0): real {
        const date = new Date(y, mo - 1, d, h, mi, s);
        return date.getFullYear() === y && date.getMonth() === mo - 1 && date.getDate() === d && date.getHours() === h && date.getMinutes() === mi && date.getSeconds() === s ? date.getTime() / 1000 : NaN;
    }

    function serialize(list: var): string {
        const two = n => String(n).padStart(2, "0");
        return list.map(e => {
            const d = new Date(e.at * 1000);
            return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) + "T" + two(d.getHours()) + ":" + two(d.getMinutes()) + "\t" + e.title + (e.venue ? "\t" + e.venue : "");
        }).join("\n") + "\n";
    }

    function buildIcs(list: var): string {
        const two = n => String(n).padStart(2, "0");
        const esc = v => String(v ?? "").replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\r\n|\r|\n/g, "\\n");
        const fold = line => {
            let out = "", cur = "", bytes = 0;
            for (const ch of line) {
                const cp = ch.codePointAt(0);
                const b = cp < 128 ? 1 : cp < 2048 ? 2 : cp < 65536 ? 3 : 4;
                if (bytes + b > 75) {
                    out += cur + "\r\n";
                    cur = " ";
                    bytes = 1;
                }
                cur += ch;
                bytes += b;
            }
            return out + cur;
        };
        const stamp = new Date();
        const utc = stamp.getUTCFullYear() + String(stamp.getUTCMonth() + 1).padStart(2, "0") + two(stamp.getUTCDate()) + "T" + two(stamp.getUTCHours()) + two(stamp.getUTCMinutes()) + two(stamp.getUTCSeconds()) + "Z";
        const lines = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//UmmItOS//Countdown//EN"];
        for (const e of list) {
            const d = new Date(e.at * 1000);
            const clean = String(e.title ?? "").replace(/[^A-Za-z0-9]+/g, "-").replace(/^-+|-+$/g, "");
            lines.push("BEGIN:VEVENT");
            lines.push("UID:ummitos-countdown-" + e.at + "-" + clean + "@ummitos");
            lines.push("DTSTAMP:" + utc);
            lines.push("DTSTART:" + String(d.getFullYear()).padStart(4, "0") + two(d.getMonth() + 1) + two(d.getDate()) + "T" + two(d.getHours()) + two(d.getMinutes()) + two(d.getSeconds()));
            lines.push("SUMMARY:" + esc(e.title));
            if ((e.venue ?? "") !== "")
                lines.push("LOCATION:" + esc(e.venue));
            lines.push("END:VEVENT");
        }
        lines.push("END:VCALENDAR");
        return lines.map(fold).join("\r\n") + "\r\n";
    }

    function parseIcs(text: string): var {
        const unfold = [];
        for (const line of String(text ?? "").split(/\r\n|\r|\n/)) {
            if ((line.startsWith(" ") || line.startsWith("\t")) && unfold.length > 0)
                unfold[unfold.length - 1] += line.slice(1);
            else
                unfold.push(line);
        }
        const unesc = v => v.replace(/\\(.)/g, (_, c) => c === "n" || c === "N" ? "\n" : c);
        const clean = v => unesc(v).replace(/[\t\r\n\u2028\u2029]+/g, " ").trim();
        const out = [];
        let cur = null;
        for (const line of unfold) {
            const head = line.trim().toUpperCase();
            if (head === "BEGIN:VEVENT") {
                cur = {
                    title: "",
                    venue: "",
                    at: NaN
                };
                continue;
            }
            if (head === "END:VEVENT") {
                if (cur && cur.title !== "" && !isNaN(cur.at))
                    out.push({
                        title: cur.title,
                        venue: cur.venue,
                        at: cur.at
                    });
                cur = null;
                continue;
            }
            if (!cur)
                continue;
            const i = line.indexOf(":");
            if (i < 0)
                continue;
            const name = line.slice(0, i).split(";")[0].trim().toUpperCase();
            const value = line.slice(i + 1);
            if (name === "SUMMARY")
                cur.title = clean(value);
            else if (name === "LOCATION")
                cur.venue = clean(value);
            else if (name === "DTSTART") {
                const m = value.trim().match(/^(\d{4})(\d{2})(\d{2})(?:[Tt](\d{2})(\d{2})(\d{2})?[Zz]?)?$/);
                cur.at = m ? root.seconds(Number(m[1]), Number(m[2]), Number(m[3]), Number(m[4] ?? 0), Number(m[5] ?? 0), Number(m[6] ?? 0)) : NaN;
            }
        }
        return out.sort((a, b) => a.at - b.at);
    }

    function exportIcs(): string {
        ics.setText(root.buildIcs(root.list));
        return I18n.t("Exported %1 item(s) to Downloads/ummitos-countdown.ics.").arg(root.list.length);
    }

    function importIcs(): string {
        ics.reload();
        ics.waitForJob();
        if (!ics.loaded)
            return I18n.t("No ummitos-countdown.ics in Downloads.");
        let added = 0, skipped = 0;
        const now = Date.now();
        const merged = root.list.slice();
        for (const e of root.parseIcs(ics.text())) {
            if (e.at * 1000 <= now)
                continue;
            if (merged.some(x => x.at === e.at && x.title === e.title)) {
                skipped++;
                continue;
            }
            merged.push(e);
            added++;
        }
        root.save(merged.sort((a, b) => a.at - b.at));
        return I18n.t("Imported %1, skipped %2 duplicate(s).").arg(added).arg(skipped);
    }

    function format(left: real): string {
        const minutes = Math.floor(Math.max(0, left) / 60);
        const d = Math.floor(minutes / 1440), h = Math.floor(minutes / 60) % 24, m = minutes % 60;
        if (minutes < 1)
            return "<1m";
        return (d > 0 ? d + "d " : "") + (d > 0 || h > 0 ? h + "h " : "") + m + "m";
    }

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

    function read(title: string, when: string, venue: string): var {
        const clean = v => Array.from(String(v ?? "").replace(/[\t\r\n\u2028\u2029]+/g, " ").trim()).slice(0, Theme.countdown.titleMax).join("").trim();
        const name = clean(title);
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
                venue: clean(venue),
                at: at
            }
        };
    }

    function add(title: string, when: string, venue: string): string {
        const got = root.read(title, when, venue);
        if (got.why === "")
            root.save(root.list.concat([got.item]).sort((a, b) => a.at - b.at));
        return got.why;
    }

    function edit(at: real, title: string, newTitle: string, when: string, venue: string): string {
        const i = root.list.findIndex(e => e.at === at && e.title === title);
        if (i < 0)
            return "That one is gone.";
        const got = root.read(newTitle, when, venue);
        if (got.why !== "")
            return got.why;
        if (root.pin && root.pin.at === at && root.pin.title === title)
            root.pin = got.item;
        root.save(root.list.map((e, j) => j === i ? got.item : e).sort((a, b) => a.at - b.at));
        return "";
    }

    function input(at: real): string {
        const d = new Date(at * 1000);
        const two = n => String(n).padStart(2, "0");
        return d.getFullYear() + "-" + two(d.getMonth() + 1) + "-" + two(d.getDate()) + " " + two(d.getHours()) + ":" + two(d.getMinutes());
    }

    function stamp(at: real): string {
        return new Date(at * 1000).toLocaleString(I18n.locale, I18n.t("ddd d MMM yyyy, HH:mm"));
    }

    function remove(at: real, title: string): void {
        const i = root.list.findIndex(e => e.at === at && e.title === title);
        if (i >= 0)
            root.save(root.list.filter((_, j) => j !== i));
    }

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
        Notifs.say("Countdown", summary, hit.item.title + " · " + when + (hit.item.venue ? " · " + hit.item.venue : ""), lead < 3600 ? "critical" : "normal");
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.file.replace(/\/[^/]*$/, "")]);
        Quickshell.execDetached(["mkdir", "-p", root.icsPath.replace(/\/[^/]*$/, "")]);
    }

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

    FileView {
        id: ics

        path: root.icsPath
        printErrors: false
    }
}
