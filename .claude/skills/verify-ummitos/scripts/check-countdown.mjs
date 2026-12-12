#!/usr/bin/env node
import { relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const file = process.argv[2] ? relative(repo, resolve(process.argv[2])) : "configs/quickshell/services/Countdown.qml";
const TITLE_MAX = 40;
const seconds = lift(file, ["seconds"]);
const parse = lift(file, ["parse"], { state: { root: { seconds } } });
const serialize = lift(file, ["serialize"]);
const format = lift(file, ["format"]);
const crossed = lift(file, ["crossed"]);
const theme = { Theme: { countdown: { titleMax: TITLE_MAX } } };
const read = lift(file, ["read"], { state: { root: { seconds } }, stubs: theme });
function mkAdd(list) {
    const saved = [];
    const add = lift(file, ["add"], { state: { root: { seconds, read, list, save: l => saved.push(l) } } });
    return { add, saved };
}
function mkEdit(list, pin = null) {
    const saved = [];
    const root = { seconds, read, list, pin, save: l => saved.push(l) };
    const edit = lift(file, ["edit"], { state: { root } });
    return { edit, saved, root };
}
const input = lift(file, ["input"]);
const buildIcs = lift(file, ["buildIcs"]);
const parseIcs = lift(file, ["parseIcs"], { state: { root: { seconds } } });
function qtText(s) {
    const argable = str => ({ arg: v => { const next = str.replace(/%\d+/, v); return /%\d+/.test(next) ? argable(next) : next; } });
    return /%\d+/.test(s) ? argable(s) : s;
}
function mkImport(list, text, loaded = true) {
    const saved = [];
    const root = { list, parseIcs, save: l => saved.push(l) };
    const ics = { loaded, reload: () => {}, waitForJob: () => {}, text: () => text };
    const importIcs = lift(file, ["importIcs"], { state: { root, ics }, stubs: { I18n: { t: qtText } } });
    return { importIcs, saved };
}
function mkExport(list) {
    const captured = [];
    const root = { list, buildIcs };
    const ics = { setText: t => captured.push(t) };
    const exportIcs = lift(file, ["exportIcs"], { state: { root, ics }, stubs: { I18n: { t: qtText } } });
    return { exportIcs, captured };
}

let seed = 11;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
const pick = list => list[below(list.length)];
const range = (a, b) => a + below(b - a + 1);

let failures = 0;
const shown = new Set();
function fail(what, input) {
    const kind = what.replace(/\(.*\)|\d+/g, "");
    if (failures++ < 12 || (!shown.has(kind) && shown.size < 40)) console.log(`FAIL ${what}\n     ${JSON.stringify(input, (_, v) => (typeof v === "number" && isNaN(v) ? "NaN" : v)).slice(0, 300)}`);
    shown.add(kind);
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const sameNum = (a, b) => (isNaN(a) && isNaN(b)) || a === b;

const originalTz = process.env.TZ;
const zones = [undefined, "America/New_York", "Europe/London", "Australia/Lord_Howe", "Asia/Hong_Kong"];
const wallFormats = {};
function wall(t, zone) {
    const f = (wallFormats[zone] ??= new Intl.DateTimeFormat("en-US", { timeZone: zone, hourCycle: "h23", year: "numeric", month: "numeric", day: "numeric", hour: "numeric", minute: "numeric" }));
    const p = Object.fromEntries(f.formatToParts(new Date(t * 1000)).map(x => [x.type, Number(x.value)]));
    return [p.year, p.month, p.day, p.hour, p.minute];
}

const dim = (y, m) => (m === 2 ? (y % 4 === 0 && (y % 100 !== 0 || y % 400 === 0) ? 29 : 28) : [4, 6, 9, 11].includes(m) ? 30 : 31);
function refSeconds(zone, y, mo, d, h, mi) {
    if (!(mo >= 1 && mo <= 12 && d >= 1 && d <= dim(y, mo) && h >= 0 && h <= 23 && mi >= 0 && mi <= 59)) return NaN;
    const base = Date.UTC(y, mo - 1, d, h, mi) / 1000;
    const offsets = new Set([-86400, 0, 86400].map(s => { const w = wall(base + s, zone); return Date.UTC(w[0], w[1] - 1, w[2], w[3], w[4]) / 1000 - (base + s); }));
    const hits = [...offsets].map(o => base - o).filter(t => same(wall(t, zone), [y, mo, d, h, mi]));
    return hits.length ? Math.min(...hits) : NaN;
}

const pool = [..."abcxyzABCXYZ0123456789 -_.,:;!?()[]'\"/\\#é漢字你好😀"];
function title(min = 1, max = 80) {
    const n = range(min, max);
    const s = Array.from({ length: n }, () => pick(pool));
    s[0] = s[0] === " " ? "x" : s[0];
    s[n - 1] = s[n - 1] === " " ? "y" : s[n - 1];
    return s.join("");
}
function validParts() {
    return [range(1970, 2100), range(1, 12), 0, range(0, 23), range(0, 59)].map((v, i, a) => (i === 2 ? range(1, dim(a[0], a[1])) : v));
}
function nearChange() {
    const [mo, d] = pick([[3, 8], [3, 29], [10, 25], [11, 1], [4, 5], [10, 4], [3, 7], [10, 24]]);
    return [pick([2026, 2025, 2027]), mo, d + below(2), range(0, 4), pick([0, 30, 59])];
}
const randomLocal = () => (below(4) === 0 ? nearChange() : validParts());
const canon = list => list.map(e => `${e.at}\t${e.title}\t${e.venue ?? ""}`).sort();
const clock = at => wall(at, undefined);

function suite(zone) {
    if (zone === undefined) { if (originalTz === undefined) delete process.env.TZ; else process.env.TZ = originalTz; }
    else process.env.TZ = zone;
    const tag = zone ?? "local";

    for (const [name, args] of [["31 Feb", [2026, 2, 31, 9, 0]], ["month 13", [2026, 13, 1, 9, 0]], ["month 0", [2026, 0, 1, 9, 0]], ["hour 24", [2026, 1, 1, 24, 0]], ["minute 60", [2026, 1, 1, 0, 60]],
        ["29 Feb in a common year", [2025, 2, 29, 9, 0]], ["31 Apr", [2026, 4, 31, 9, 0]], ["day 0", [2026, 1, 0, 9, 0]], ["hour -1", [2026, 1, 1, -1, 0]], ["minute -1", [2026, 1, 1, 0, -1]], ["1900 is not a leap year", [1900, 2, 29, 0, 0]]])
        if (!isNaN(seconds(...args))) fail(`[${tag}] seconds ${name} is not NaN`, args);
    for (const [name, args] of [["29 Feb leap", [2024, 2, 29, 23, 59]], ["2000 is a leap year", [2000, 2, 29, 0, 0]], ["31 Dec", [2026, 12, 31, 23, 59]], ["midnight", [2026, 12, 12, 0, 0]]])
        if (!sameNum(seconds(...args), refSeconds(zone, ...args)) || isNaN(seconds(...args))) fail(`[${tag}] seconds ${name}`, args);
    if (zone === "America/New_York") {
        if (!isNaN(seconds(2026, 3, 8, 2, 30))) fail("[NY] a time in the spring-forward gap is not NaN", 0);
        if (isNaN(seconds(2026, 11, 1, 1, 30))) fail("[NY] a repeated autumn hour is NaN", 0);
        if (seconds(2026, 3, 8, 3, 0) - seconds(2026, 3, 8, 1, 59) !== 60) fail("[NY] the minute across the gap is not 60 s", 0);
    }
    for (let i = 0; i < 4000; i++) {
        const a = below(3) === 0 ? [range(1970, 2100), range(-1, 14), range(-1, 33), range(-1, 25), range(-1, 61)] : randomLocal();
        const got = seconds(...a), want = refSeconds(zone, ...a);
        if (!sameNum(got, want)) fail(`[${tag}] seconds differs from the reference (${want})`, { a, got });
    }

    for (let i = 0; i < 3000; i++) {
        const list = [];
        for (let k = below(9); k > 0; k--) {
            const at = seconds(...randomLocal());
            if (!isNaN(at)) list.push({ title: title(), at: below(6) === 0 && list.length ? pick(list).at : at });
        }
        const text = serialize(list);
        const back = parse(text);
        if ((list.length && text.split("\n").length !== list.length + 1) || !text.endsWith("\n")) fail(`[${tag}] serialize is not one line per entry`, { list, text });
        if (!same(canon(back), canon(list))) { fail(`[${tag}] parse(serialize(list)) differs`, { list, back }); continue; }
        if (back.some((e, j) => j && back[j - 1].at > e.at)) fail(`[${tag}] parse is not sorted by at`, back);
    }
    if (!same(parse(serialize([])), []) || serialize([]) !== "\n") fail(`[${tag}] empty list`, serialize([]));
    {
        const text = "2026-06-01T09:00\tb\n2026-01-01T09:00\ta\n2026-03-01T09:00\tc\n";
        if (!same(parse(text).map(e => e.title), ["a", "c", "b"])) fail(`[${tag}] parse order`, parse(text));
        if (serialize([{ title: "Maths 數學", at: seconds(2026, 12, 12, 9, 5) }]) !== "2026-12-12T09:05\tMaths 數學\n") fail(`[${tag}] serialize format`, 0);
        if (serialize([{ title: "Maths", venue: "Room 101", at: seconds(2026, 12, 12, 9, 5) }]) !== "2026-12-12T09:05\tMaths\tRoom 101\n") fail(`[${tag}] serialize venue format`, 0);
        { const [v, plain] = parse("2026-12-12T09:05\tMaths\tRoom 101\n2026-12-12T10:00\tGym\n");
          if (!v || v.venue !== "Room 101" || !plain || plain.venue !== "") fail(`[${tag}] parse venue`, parse("2026-12-12T09:05\tMaths\tRoom 101\n2026-12-12T10:00\tGym\n")); }
    }

    const valid = () => { const a = validParts(); const p = (n, w = 2) => String(n).padStart(w, "0"); return [`${p(a[0], 4)}-${p(a[1])}-${p(a[2])}T${p(a[3])}:${p(a[4])}\t${title()}`, a]; };
    const refLine = line => {
        const m = /^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2})\t([^]*)$/.exec(line);
        if (!m) return null;
        const parts = m[6].split("\t");
        if (parts[0].trim() === "" || /[\r\u2028\u2029]/.test(m[6])) return null;
        const at = refSeconds(zone, ...m.slice(1, 6).map(Number));
        return isNaN(at) ? null : `${at}\t${parts[0].trim()}\t${(parts[1] ?? "").trim()}`;
    };
    const junk = [..."0123456789-T:\t\n\r \u2028abé漢"];
    for (let i = 0; i < 4000; i++) {
        let lines;
        const r = below(4);
        if (r === 0) lines = Array.from({ length: range(0, 60) }, () => pick(junk)).join("");
        else {
            lines = Array.from({ length: range(1, 6) }, () => {
                let [l] = valid();
                const cut = below(l.length);
                return pick([l, l, l.slice(0, cut) + l.slice(cut + 1), l.replace("\t", " "), l.replace("T", " "), l.slice(0, 17), l.slice(0, 17) + "\t", l.slice(0, cut) + pick(junk) + l.slice(cut), l + "\r", " " + l]);
            }).join(pick(["\n", "\n", "\n\n"]));
        }
        let got;
        try { got = parse(lines); } catch (e) { fail(`[${tag}] parse threw`, { lines, e: String(e) }); continue; }
        const want = lines.split("\n").map(refLine).filter(x => x !== null).sort();
        if (!same(canon(got), want)) fail(`[${tag}] parse kept or dropped a wrong line`, { lines, got: canon(got), want });
        if (got.some(e => e.title === "" || isNaN(e.at))) fail(`[${tag}] parse kept an empty title or a bad date`, { lines, got });
    }
    for (const bad of ["", "\n", "garbage", "2026-02-31T09:00\tx", "2026-12-12T09:00x", "2026-12-12T09:00\t", "2026-12-12T24:00\tx", "2026-12-12T09:60\tx", "2026-13-12T09:00\tx", "12-12T09:00\tx", "2026-12-12T09:00\r\n"])
        if (parse(bad).length) fail(`[${tag}] parse kept a malformed line`, bad);
    if (zone === "America/New_York" && parse("2026-03-08T02:30\tgap\n2026-03-08T03:30\tok\n").map(e => e.title).join() !== "ok") fail("[NY] a line inside the gap is kept", 0);

    const now = Date.now();
    const fmt = (t, sep, pad) => { const w = wall(t, zone), p = n => (pad ? String(n).padStart(2, "0") : String(n)); return `${w[0]}-${p(w[1])}-${p(w[2])}${sep}${p(w[3])}:${String(w[4]).padStart(2, "0")}`; };
    const NAME = "Give it a name.", REAL = "Use a real date and time, written YYYY-MM-DD HH:MM.", PAST = "That time has already passed.";
    const futureAt = () => Math.floor(now / 60000) * 60 + range(2, 400) * 86400 + below(1440) * 60;
    {
        const { add, saved } = mkAdd([]);
        for (const t of ["", " ", "   ", "\t", "\n", " \t\r\n "]) if (add(t, "2099-01-01 09:00") !== NAME) fail(`[${tag}] add empty title`, t);
        for (const w of ["", "tomorrow", "2099-13-01 10:00", "2099-02-30 10:00", "2099-12-12 24:00", "2099-12-12 09:60", "2099-12-12 9:5", "2099-12-12", "2099/12/12 09:00", "99-12-12 09:00", "2099-12-12 09:00:00", "x2099-12-12 09:00", "2099-12-12 09:00x", "12099-12-12 09:00", "2099-12-12  09:00", "2099-1-1T25:00"])
            if (add("Exam", w) !== REAL) fail(`[${tag}] add malformed date`, w);
        for (const w of ["2000-01-01 00:00", "2000-01-01T00:00", "2020-6-6 6:06", fmt(now / 1000 - 3600 * 24, " ", true)])
            if (add("Exam", w) !== PAST) fail(`[${tag}] add past date`, w);
        if (add("", "nonsense") !== NAME) fail(`[${tag}] name is checked first`, 0);
        if (saved.length) fail(`[${tag}] add saved on a rejection`, saved);
        if (add("  Final \t exam\n", "2099-12-12 09:00") !== "" || saved.length !== 1) fail(`[${tag}] add did not accept a valid one`, saved);
        else if (saved[0][0].title !== "Final   exam" || saved[0][0].at !== seconds(2099, 12, 12, 9, 0)) fail(`[${tag}] add saved the wrong entry`, saved);
        if (add("T", " 2099-1-2 3:04 ") !== "" || saved[1][0].at !== seconds(2099, 1, 2, 3, 4)) fail(`[${tag}] add did not accept a short form`, saved);
        if (add("Exam", "2099-01-01 09:00", "Main \t Hall\n") !== "" || saved[2][0].venue !== "Main   Hall") fail(`[${tag}] add venue not sanitised or saved`, saved[2]);
    }
    {
        const A = { title: "Maths", venue: "", at: seconds(2099, 3, 1, 9, 0) }, B = { title: "Java", venue: "", at: seconds(2099, 5, 1, 9, 0) };
        const rows = () => [A, B].map(e => ({ ...e }));
        let ctx = mkEdit(rows());
        for (const t of ["", " ", "\t\n"]) if (ctx.edit(A.at, A.title, t, "2099-01-01 09:00") !== NAME) fail(`[${tag}] edit empty title`, t);
        for (const w of ["", "tomorrow", "2099-02-30 10:00", "2099-12-12 24:00", "2099-12-12"]) if (ctx.edit(A.at, A.title, "x", w) !== REAL) fail(`[${tag}] edit malformed date`, w);
        for (const w of ["2000-01-01 00:00", fmt(now / 1000 - 3600 * 24, " ", true)]) if (ctx.edit(A.at, A.title, "x", w) !== PAST) fail(`[${tag}] edit past date`, w);
        if (ctx.saved.length) fail(`[${tag}] edit saved on a rejection`, ctx.saved);
        if (ctx.edit(123, "nothing", "x", "2099-01-01 09:00") !== "That one is gone." || ctx.saved.length) fail(`[${tag}] edit of a missing item`, ctx.saved);
        ctx = mkEdit(rows());
        if (ctx.edit(A.at, A.title, " Algebra ", "2099-07-01 10:30") !== "") fail(`[${tag}] edit refused a valid change`, 0);
        else if (!same(ctx.saved[0], [{ title: "Java", venue: "", at: B.at }, { title: "Algebra", venue: "", at: seconds(2099, 7, 1, 10, 30) }].sort((x, y) => x.at - y.at))) fail(`[${tag}] edit saved the wrong list`, ctx.saved[0]);
        ctx = mkEdit(rows());
        if (ctx.edit(A.at, A.title, "Maths", "2099-03-01 09:00", " Gym ") !== "" || ctx.saved[0].find(e => e.title === "Maths")?.venue !== "Gym") fail(`[${tag}] edit venue not saved`, ctx.saved[0]);
        ctx = mkEdit(rows());
        ctx.edit(A.at, A.title, "Maths", "2099-03-01 09:00");
        if (!same(ctx.saved[0], rows())) fail(`[${tag}] saving an item unchanged altered it`, ctx.saved[0]);
        ctx = mkEdit(rows(), { at: A.at, title: A.title });
        ctx.edit(A.at, A.title, "Algebra", "2099-07-01 08:00");
        if (!ctx.root.pin || ctx.root.pin.title !== "Algebra" || ctx.root.pin.at !== seconds(2099, 7, 1, 8, 0)) fail(`[${tag}] the card's pin did not follow the edit`, ctx.root.pin);
        ctx = mkEdit(rows(), { at: B.at, title: B.title });
        ctx.edit(A.at, A.title, "Algebra", "2099-07-01 08:00");
        if (ctx.root.pin.title !== "Java") fail(`[${tag}] editing another item moved the pin`, ctx.root.pin);
        for (let i = 0; i < 300; i++) {
            const at = Math.floor(now / 60000) * 60 + range(2, 400) * 86400 + below(1440) * 60;
            const back = parse(serialize([{ title: "x", at }]))[0];
            if (!back) continue;
            const text = input(back.at);
            if (!/^\d{4}-\d\d-\d\d \d\d:\d\d$/.test(text)) fail(`[${tag}] input has the wrong shape`, text);
            const { add, saved } = mkAdd([]);
            if (add("x", text) !== "" || saved[0][0].at !== back.at) fail(`[${tag}] input does not round-trip through add`, { text, at: back.at });
        }
    }
    for (let i = 0; i < 3000; i++) {
        const named = x => { const back = parse(serialize([{ title: "x", at: x }]))[0]; return back ? back.at : x; };
        const existing = Array.from({ length: below(5) }, () => ({ title: title(), at: named(futureAt()) }));
        const frozen = JSON.stringify(existing);
        const { add, saved } = mkAdd(existing);
        const rawChars = [...pool, "\t", "\n", "\r", "\t\t", "\r\n", "\u2028", " ", " "];
        const t = Array.from({ length: range(0, 120) }, () => pick(rawChars)).join("");
        let name = "", run = false;
        for (const c of t) { if ("\t\r\n\u2028\u2029".includes(c)) { if (!run) name += " "; run = true; } else { name += c; run = false; } }
        name = Array.from(name.trim()).slice(0, TITLE_MAX).join("").trim();
        const kind = below(5);
        let when, want;
        const at = futureAt();
        if (kind === 0) { when = pick(["", "x", fmt(at, " ", true).replace(/\d\d$/, "7"), "2099-02-30 10:00", "2099-13-01 10:00", "2099-12-12 24:00", "2099-12-12 09:60", "2099-04-31 10:00"]); want = REAL; }
        else if (kind === 1) { const p = range(1, 3000) * 3600; when = fmt(now / 1000 - p, pick([" ", "T"]), below(2) === 0); want = PAST; }
        else { when = " " + fmt(at, pick([" ", "T"]), below(2) === 0) + " "; want = ""; }
        if (name === "") want = NAME;
        const got = add(t, when);
        if (got !== want) { fail(`[${tag}] add returned the wrong message`, { t, when, got, want }); continue; }
        if (JSON.stringify(existing) !== frozen) fail(`[${tag}] add changed the list in place`, existing);
        if (want !== "") { if (saved.length) fail(`[${tag}] add saved on a rejection`, { t, when }); continue; }
        const next = saved[0], mine = next?.find(e => e.title === name && e.at === seconds(...when.trim().split(/[-T :]+/).map(Number)));
        if (saved.length !== 1 || next.length !== existing.length + 1 || !mine) { fail(`[${tag}] add saved the wrong list`, { t, when, name, saved }); continue; }
        if (next.some((e, j) => j && next[j - 1].at > e.at)) fail(`[${tag}] add saved an unsorted list`, next);
        if ([...mine.title].length > TITLE_MAX || /[\t\r\n]/.test(mine.title) || mine.title !== mine.title.trim() || /[\ud800-\udbff]$/.test(mine.title)) fail(`[${tag}] saved title is too long or has a tab or newline or an edge space or half an emoji`, mine);
        const text = serialize(next);
        const back = parse(text);
        if (text.split("\n").length !== next.length + 1 || back.length !== next.length || !same(canon(back), canon(next))) fail(`[${tag}] a saved entry does not survive serialize and parse`, { title: mine.title, text: text.slice(-120) });
    }
}

const refFormat = left => {
    const mins = (Math.max(0, Math.floor(left)) - (Math.max(0, Math.floor(left)) % 60)) / 60;
    if (mins < 1) return "<1m";
    const days = (mins - (mins % 1440)) / 1440, hours = ((mins - (mins % 60)) / 60) % 24;
    const parts = [];
    if (days) parts.push(`${days}d`);
    if (days || hours) parts.push(`${hours}h`);
    parts.push(`${mins % 60}m`);
    return parts.join(" ");
};
for (const [left, want] of [[0, "<1m"], [59, "<1m"], [59.9, "<1m"], [60, "1m"], [119, "1m"], [3599, "59m"], [3600, "1h 0m"], [86399, "23h 59m"], [86400, "1d 0h 0m"], [90061, "1d 1h 1m"], [-5, "<1m"], [-1e9, "<1m"], [10 * 86400 + 15 * 3600 + 38 * 60, "10d 15h 38m"]])
    if (format(left) !== want) fail(`format(${left}) want "${want}"`, format(left));
const maxLeft = 400 * 86400;
let lastMinutes = Infinity, formatted = 0;
for (let s = maxLeft; s >= 0; s--) {
    const got = format(s);
    if (s < 60 ? got !== "<1m" : got !== refFormat(s)) { fail(`format(${s}) differs from the reference (${refFormat(s)})`, got); break; }
    const m = /^(?:(\d+)d )?(?:(\d+)h )?(\d+)m$/.exec(got);
    const total = got === "<1m" ? 0 : (m ? Number(m[1] ?? 0) * 1440 + Number(m[2] ?? 0) * 60 + Number(m[3]) : NaN);
    if (!(total <= lastMinutes) || (s > 0 && total < 0)) { fail(`format rose or went negative at ${s} s`, { got, lastMinutes }); break; }
    lastMinutes = total;
    formatted++;
}
for (let i = 0; i < 20000; i++) {
    const left = (below(3) === 0 ? -below(1000) : below(maxLeft * 1000)) / 1000 + below(2) * 0.5;
    if (format(left) !== refFormat(left)) fail(`format(${left}) differs on a fraction`, format(left));
}

const refCrossed = (items, before, after, leads) => {
    const out = [];
    for (const e of items) {
        const start = e.at * 1000;
        if (start <= after) continue;
        const reached = leads.filter(l => start - l * 1000 > before && start - l * 1000 <= after);
        if (reached.length) out.push({ item: e, lead: Math.min(...reached) });
    }
    return out;
};
{
    const L = [86400, 3600, 600], it = at => ({ title: "x", at });
    const run = (items, b, a, l = L) => crossed(items, b, a, l).map(h => [h.item.at, h.lead]);
    const cases = [
        ["lead inside window", () => run([it(10000)], 10000e3 - 3601e3, 10000e3 - 3599e3), [[10000, 3600]]],
        ["lead at after is included", () => run([it(10000)], 10000e3 - 3601e3, 10000e3 - 3600e3), [[10000, 3600]]],
        ["lead at before is not", () => run([it(10000)], 10000e3 - 3600e3, 10000e3 - 3599e3), []],
        ["nearest of two", () => run([it(100000)], 100000e3 - 87000e3, 100000e3 - 3000e3), [[100000, 3600]]],
        ["nearest of all three after a long sleep", () => run([it(100000)], 100000e3 - 90000e3, 100000e3 - 100e3), [[100000, 600]]],
        ["begun is never reported", () => run([it(100)], 0, 100e3), []],
        ["begun long ago", () => run([it(100)], 0, 1e9), []],
        ["before >= after", () => run([it(10000)], 5e6, 5e6), []],
        ["before > after", () => run([it(10000)], 9e6, 1e6), []],
        ["no leads", () => run([it(10000)], 0, 9e6, []), []],
        ["no items", () => run([], 0, 9e6), []],
        ["unsorted leads still nearest", () => run([it(100000)], 100000e3 - 90000e3, 100000e3 - 100e3, [600, 86400, 3600]), [[100000, 600]]],
    ];
    for (const [name, f, want] of cases) if (!same(f(), want)) fail(`crossed ${name}`, f());

    const grid = 60;
    for (let i = 0; i < 30000; i++) {
        const items = Array.from({ length: below(7) }, () => ({ title: String(i), at: range(0, 400) * grid }));
        const leads = Array.from({ length: below(5) }, () => range(0, 12) * grid * pick([1, 1, 5]));
        const B = range(0, 400) * grid * 1000 + pick([0, 0, 500, 7000]);
        const A = B + pick([0, 1, 1000, 20000, 60000, range(0, 100) * 60000, range(0, 500) * 600000]) - pick([0, 0, 0, 30000]);
        const got = crossed(items, B, A, leads);
        const want = refCrossed(items, B, A, leads);
        if (!same(got, want)) { fail("crossed differs from the reference", { items, B, A, leads, got, want }); continue; }
        if (new Set(got.map(h => h.item)).size !== got.length) fail("crossed reports an item twice", { items, B, A, leads });
        if (got.some(h => h.item.at * 1000 <= A || !leads.includes(h.lead))) fail("crossed reports one that begun or a made-up lead", { items, B, A, leads, got });
        if (B >= A && got.length) fail("crossed reports in an empty window", { items, B, A, leads });
        if (A > B) {
            const cuts = [B];
            for (let t = B; t < A;) cuts.push((t = Math.min(A, t + pick([1000, 20000, 20000, 20000, 90000, 1e6, 6e7]))));
            const seen = new Map(), last = new Map();
            for (let j = 1; j < cuts.length; j++)
                for (const h of crossed(items, cuts[j - 1], cuts[j], leads)) {
                    const key = items.indexOf(h.item);
                    if ((seen.get(key) ?? new Set()).has(h.lead)) fail("a lead was reported twice for one item across adjacent windows", { items, cuts, leads });
                    seen.set(key, (seen.get(key) ?? new Set()).add(h.lead));
                    if (h.item.at * 1000 <= cuts[j]) fail("a window reported an item that had begun", { items, cuts, leads });
                    last.set(key, Math.min(last.get(key) ?? Infinity, h.lead));
                }
            items.forEach((e, k) => {
                const joined = got.find(h => h.item === e)?.lead;
                if (e.at * 1000 > A && (last.get(k) ?? undefined) !== joined) fail("the windows' notices differ from the joined window's nearest lead", { items, B, A, leads, k, windows: last.get(k), joined });
                if (e.at * 1000 <= A && joined !== undefined) fail("joined window reported a begun item", { e, B, A });
            });
        }
    }
}

{
    const at = seconds(2026, 12, 12, 9, 5);
    if (seconds(2026, 12, 12, 9, 5, 30) !== at + 30) fail("seconds with seconds differs", seconds(2026, 12, 12, 9, 5, 30));
    const one = buildIcs([{ title: "Maths, part; 1 \\ final", venue: "Hall A, Room 1; east", at }]);
    if (!one.startsWith("BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:") || !one.endsWith("END:VCALENDAR\r\n")) fail("buildIcs header or footer", one.slice(0, 80));
    if (!one.includes("UID:ummitos-countdown-" + at + "-Maths-part-1-final@ummitos\r\n")) fail("buildIcs UID", one);
    if (!/^DTSTAMP:\d{8}T\d{6}Z$/m.test(one.replace(/\r\n/g, "\n"))) fail("buildIcs DTSTAMP is not UTC", one);
    if (!one.includes("DTSTART:20261212T090500\r\n")) fail("buildIcs DTSTART is not local floating", one);
    if (!one.includes("SUMMARY:Maths\\, part\\; 1 \\\\ final\r\n")) fail("buildIcs SUMMARY escaping", one);
    if (!one.includes("LOCATION:Hall A\\, Room 1\\; east\r\n")) fail("buildIcs LOCATION escaping", one);
    if (buildIcs([{ title: "Gym", at }]).includes("LOCATION:")) fail("buildIcs writes an empty LOCATION", 0);
    if (one.includes("\t") || one.split("\r\n").some(l => l.endsWith("\t"))) fail("buildIcs contains a tab", one);
    const nl = buildIcs([{ title: "Line one\nLine two", at }]);
    if (!nl.includes("SUMMARY:Line one\\nLine two")) fail("buildIcs newline escaping", nl);
    if (parseIcs(nl)[0]?.title !== "Line one Line two") fail("parseIcs newline becomes a space for storage", parseIcs(nl));

    const longTitle = "漢字你好😀".repeat(20) + " exam, final; oral";
    const list = [
        { title: "Gym", venue: "", at: seconds(2026, 12, 13, 18, 0) },
        { title: longTitle, venue: "禮堂 Room 101 with a very long name for folding", at },
        { title: "Maths 數學", venue: "Room 101", at: seconds(2026, 12, 11, 9, 5) },
    ];
    const text = buildIcs(list);
    const lines = text.split("\r\n");
    if (lines.some(l => Buffer.byteLength(l, "utf8") > 75)) fail("buildIcs folds over 75 octets", lines.map(l => Buffer.byteLength(l, "utf8")));
    if (!lines.some(l => l.startsWith(" "))) fail("buildIcs did not fold a long line", lines);
    const back = parseIcs(text);
    if (!same(canon(back), canon(list))) fail("parseIcs(buildIcs(list)) differs", { back, list });
    if (back.some((e, j) => j && back[j - 1].at > e.at)) fail("parseIcs is not sorted by at", back);
    if (!same(canon(parseIcs(text.replace(/\r\n/g, "\n"))), canon(list))) fail("parseIcs does not read LF lines", 0);

    const foreign = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//Example//Calendar//EN",
        "BEGIN:VEVENT",
        "UID:one@example",
        "DTSTART:20261212T010500Z",
        "SUMMARY:Long title that",
        "  continues here\\, with comma",
        "LOCATION:Hall A",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:two@example",
        "DTSTART;VALUE=DATE:20261213",
        "SUMMARY:All day\\; exam",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:three@example",
        "DTSTART;TZID=Asia/Hong_Kong:20261214T090000",
        "SUMMARY:Chem\\nlab",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:four@example",
        "DTSTART:20261215T090000",
        "SUMMARY:Tab folded ",
        "\tsecond part",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:five@example",
        "SUMMARY:No start",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:six@example",
        "DTSTART:20260231T090000",
        "SUMMARY:Bad date",
        "END:VEVENT",
        "BEGIN:VEVENT",
        "UID:seven@example",
        "DTSTART:20261216T090000",
        "SUMMARY:",
        "END:VEVENT",
        "END:VCALENDAR",
        "",
    ].join("\r\n");
    const wantForeign = [
        { title: "Long title that continues here, with comma", venue: "Hall A", at: seconds(2026, 12, 12, 1, 5) },
        { title: "All day; exam", venue: "", at: seconds(2026, 12, 13, 0, 0) },
        { title: "Chem lab", venue: "", at: seconds(2026, 12, 14, 9, 0) },
        { title: "Tab folded second part", venue: "", at: seconds(2026, 12, 15, 9, 0) },
    ];
    if (!same(canon(parseIcs(foreign)), canon(wantForeign))) fail("parseIcs foreign sample", { got: parseIcs(foreign), want: wantForeign });

    const keepAt = seconds(2099, 3, 1, 9, 0), addAt = seconds(2099, 5, 1, 9, 0);
    const sample = buildIcs([
        { title: "Java", venue: "Lab", at: addAt },
        { title: "Maths", venue: "New hall", at: keepAt },
        { title: "Java", venue: "Lab", at: addAt },
        { title: "Old", venue: "", at: seconds(2000, 1, 1, 9, 0) },
    ]);
    const existing = [{ title: "Maths", venue: "Old hall", at: keepAt }];
    const mergedCase = mkImport(existing, sample);
    const got = mergedCase.importIcs();
    if (got !== "Imported 1, skipped 2 duplicate(s).") fail("importIcs counts", got);
    if (mergedCase.saved.length !== 1 || !same(canon(mergedCase.saved[0]), canon([{ title: "Maths", venue: "Old hall", at: keepAt }, { title: "Java", venue: "Lab", at: addAt }]))) fail("importIcs merge keeps the existing entry and drops the past", mergedCase.saved);
    const missing = mkImport(existing, "", false);
    if (missing.importIcs() !== "No ummitos-countdown.ics in Downloads." || missing.saved.length) fail("importIcs missing file", missing.saved);

    const exportList = [
        { title: "Maths", venue: "Hall A", at },
        { title: "Gym", venue: "", at: seconds(2026, 12, 13, 18, 0) },
    ];
    const exported = mkExport(exportList);
    if (exported.exportIcs() !== "Exported 2 item(s) to Downloads/ummitos-countdown.ics.") fail("exportIcs counts", exported.captured);
    if (exported.captured.length !== 1 || exported.captured[0] !== buildIcs(exportList)) fail("exportIcs writes buildIcs of the list", exported.captured);
}

for (const zone of zones) suite(zone);
console.log(failures ? `${failures} failures` : `ok: seconds, parse, serialize, add, format (${formatted} s), crossed and ICS hold in ${zones.length} time zones`);
process.exit(failures ? 1 : 0);
