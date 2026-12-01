#!/usr/bin/env node
// check-deepseek.mjs: DeepSeek.spent() and DeepSeek.merged() against plain reference versions, on fixed and random input.
// Usage: node check-deepseek.mjs [file]   (exit 0 = holds; a file tests that copy of DeepSeek.qml, as a path from anywhere)
import { relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const file = process.argv[2] ? relative(repo, resolve(process.argv[2])) : "configs/quickshell/services/DeepSeek.qml";
const spent = lift(file, ["spent"]);
const merged = lift(file, ["merged"]);

// Seeded, so a failure repeats.
let seed = 7;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
const pick = list => list[below(list.length)];

let failures = 0;
function fail(what, input) {
    if (failures++ < 8) console.log(`FAIL ${what}\n     ${JSON.stringify(input).slice(0, 300)}`);
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

// Reference spent: sum of falls over the pairs from the last reading before `since` on.
function refSpent(series, since) {
    let base = -1;
    series.forEach((s, i) => { if (s.t < since) base = i; });
    let sum = 0;
    for (let i = Math.max(base, 0) + 1; i < series.length; i++)
        sum += Math.max(0, series[i - 1].v - series[i].v);
    return sum;
}

// Reference merged, per currency.
function refMerged(history, infos, now, keep, every) {
    const next = history.filter(s => s[0] > now - keep && s[0] <= now);
    let changed = next.length !== history.length;
    for (const e of infos) {
        const v = /^-?\d+(\.\d+)?$/.test(String(e.total_balance)) ? Number(e.total_balance) : NaN;
        if (typeof e.currency !== "string" || !/^[A-Z]{3}$/.test(e.currency) || !Number.isFinite(v)) continue;
        const rows = next.filter(s => s[1] === e.currency);
        const last = rows[rows.length - 1];
        if (!last || last[2] !== v || now - last[0] >= every) {
            next.push([now, e.currency, v]);
            changed = true;
        }
    }
    return changed ? next : null;
}

// Spent: fixed cases, then random.
const S = (...p) => p.map(([t, v]) => ({ t, v }));
for (const [name, series, since, want] of [
    ["empty", [], 0, 0],
    ["one reading", S([1, 5]), 0, 0],
    ["fall", S([1, 5], [2, 3]), 0, 2],
    ["top-up adds nothing", S([1, 5], [2, 9]), 0, 0],
    ["fall after top-up", S([1, 5], [2, 9], [3, 4]), 0, 5],
    ["fall before since is not counted", S([1, 9], [2, 5], [3, 4]), 3, 1],
    ["counted from the last reading before since", S([1, 9], [2, 5], [4, 3]), 3, 2],
    ["first reading at since has no before", S([5, 9], [6, 8]), 5, 1],
]) {
    const got = spent(series, since);
    if (got !== want) fail(`spent ${name}: want ${want}, got ${got}`, series);
}
let n = 0;
for (let i = 0; i < 20000; i++) {
    let t = below(50), v = below(100);
    const series = Array.from({ length: below(12) }, () => ({ t: (t += below(5)), v: (v = pick([v, v + below(30), Math.max(0, v - below(30)), below(100)])) }));
    const since = below(80) - 5;
    const got = spent(series, since);
    n++;
    if (got < 0) fail("spent is negative", { series, since, got });
    if (Math.abs(got - refSpent(series, since)) > 1e-9) fail(`spent differs from the reference (${refSpent(series, since)})`, { series, since, got });
    // A top-up of any size must not change the total.
    if (series.length && series.at(-1).t >= since) {
        const extra = series.concat({ t: series.at(-1).t + 1, v: series.at(-1).v + 1 + below(50) });
        if (spent(extra, since) !== got) fail("a top-up changed spent", { series, since });
    }
}

// Merged: fixed cases.
const eq = (name, got, want) => same(got, want) || fail(`merged ${name}: want ${JSON.stringify(want)}`, got);
eq("empty history records", merged([], [{ currency: "CNY", total_balance: "5.00" }], 100, 1000, 60), [[100, "CNY", 5]]);
eq("unchanged within every is null", merged([[90, "CNY", 5]], [{ currency: "CNY", total_balance: "5.00" }], 100, 1000, 60), null);
eq("unchanged after every records", merged([[30, "CNY", 5]], [{ currency: "CNY", total_balance: "5.00" }], 100, 1000, 60), [[30, "CNY", 5], [100, "CNY", 5]]);
eq("changed records at once", merged([[99, "CNY", 5]], [{ currency: "CNY", total_balance: "4.9" }], 100, 1000, 60), [[99, "CNY", 5], [100, "CNY", 4.9]]);
eq("old rows dropped, nothing new", merged([[1, "CNY", 5], [95, "CNY", 5]], [{ currency: "CNY", total_balance: "5" }], 100, 50, 60), [[95, "CNY", 5]]);
eq("bad currency ignored", merged([], [{ currency: "cny", total_balance: "1" }, { currency: "CNYY", total_balance: "1" }, { currency: "C1Y", total_balance: "1" }, { currency: "CNY\n", total_balance: "1" }, {}], 100, 1000, 60), null);
eq("bad amount ignored", merged([], [{ currency: "CNY", total_balance: "abc" }, { currency: "USD", total_balance: NaN }, { currency: "USD", total_balance: undefined }, { currency: "USD", total_balance: {} }, { currency: "USD", total_balance: "1e999" }], 100, 1000, 60), null);
eq("currencies stay apart", merged([[99, "CNY", 5]], [{ currency: "USD", total_balance: "5" }, { currency: "CNY", total_balance: "5" }], 100, 1000, 60), [[99, "CNY", 5], [100, "USD", 5]]);
const keepIn = [[50, "CNY", 1]];
eq("history is not mutated", (merged(keepIn, [{ currency: "CNY", total_balance: "2" }], 100, 1000, 60), keepIn), [[50, "CNY", 1]]);

// Merged: random.
const cur = () => pick(["CNY", "USD", "EUR"]);
const badCur = () => pick(["cny", "CN", "CNYY", "C1Y", "", " CNY", undefined, null, 5, "ＣＮＹ"]);
const badAmt = () => pick(["abc", NaN, undefined, {}, "1e999", "-Infinity", "x1"]);
const amount = () => pick([String(below(5)), below(5), (below(500) / 100).toFixed(2)]);
for (let i = 0; i < 20000; i++) {
    const now = 1000 + below(2000), keep = 1 + below(1500), every = 1 + below(400);
    let t = below(1500);
    const history = Array.from({ length: below(10) }, () => [(t += below(300)), cur(), below(5)]);
    const infos = Array.from({ length: below(5) }, () => {
        const r = below(8);
        return r === 0 ? { currency: badCur(), total_balance: amount() } : r === 1 ? { currency: cur(), total_balance: badAmt() } : { currency: cur(), total_balance: amount() };
    });
    const frozen = JSON.stringify(history);
    const got = merged(history, infos, now, keep, every);
    const want = refMerged(history, infos, now, keep, every);
    if (JSON.stringify(history) !== frozen) fail("merged changed its input", { history });
    if (!same(got, want)) { fail("merged differs from the reference", { history, infos, now, keep, every, got, want }); continue; }
    const survivors = history.filter(s => s[0] > now - keep && s[0] <= now);
    if (got === null) {
        if (survivors.length !== history.length) fail("null though rows were dropped", { history, now, keep });
        continue;
    }
    if (got.some(s => s[0] <= now - keep)) fail("a reading older than keep stays", { history, now, keep, got });
    if (got.some(s => !/^[A-Z]{3}$/.test(s[1]) || !Number.isFinite(s[2]))) fail("a bad currency or amount was recorded", { infos, got });
    if (got.length === survivors.length && survivors.length === history.length) fail("changed result with nothing new or dropped", { history, infos });
    for (const row of got.slice(survivors.length)) {
        const before = survivors.filter(s => s[1] === row[1]).at(-1);
        if (row[0] !== now) fail("a new row is not stamped now", row);
        if (before && before[2] === row[2] && now - before[0] < every && !infos.some(e => e.currency === row[1] && Number(e.total_balance) !== row[2])) fail("an unchanged amount was recorded again within every", { history, row });
    }
    for (const e of infos) {
        const v = /^-?\d+(\.\d+)?$/.test(String(e.total_balance)) ? Number(e.total_balance) : NaN;
        if (typeof e.currency !== "string" || !/^[A-Z]{3}$/.test(e.currency) || !Number.isFinite(v)) continue;
        const before = survivors.filter(s => s[1] === e.currency).at(-1);
        if (before && before[2] !== v && !got.slice(survivors.length).some(r => r[1] === e.currency && r[2] === v)) fail("a changed amount was not recorded", { history, e });
    }
}

// Feeding a long sequence keeps the history bounded.
for (let run = 0; run < 40; run++) {
    const keep = 600 + below(3000), every = 30 + below(300), codes = ["CNY", "USD"];
    const level = { CNY: 50, USD: 9 }, changes = { CNY: 0, USD: 0 };
    let history = [], now = 0, peak = { CNY: 0, USD: 0 };
    for (let step = 0; step < 3000; step++) {
        now += 1 + below(every);
        for (const c of codes) if (below(10) === 0) { level[c] = Math.max(0, level[c] + below(7) - 3); changes[c]++; }
        const next = merged(history, codes.map(c => ({ currency: c, total_balance: String(level[c]) })), now, keep, every);
        if (next) history = next;
        for (const c of codes) peak[c] = Math.max(peak[c], history.filter(s => s[1] === c).length);
    }
    for (const c of codes)
        if (peak[c] > keep / every + changes[c] + 1) fail(`history grew past keep/every + changes + 1 for ${c}`, { keep, every, rows: peak[c], changes: changes[c] });
}

// A reading from the future (a clock set back) is dropped, so it cannot block new ones.
{
    const got = merged([[5000, "CNY", 9], [900, "CNY", 8]], [{ currency: "CNY", total_balance: "7" }], 1000, 10000, 3600);
    if (!got || got.some(r => r[0] > 1000) || !got.some(r => r[0] === 1000 && r[2] === 7)) fail("a future reading stayed or the new one was not recorded", got);
}
// An empty or odd amount is not a reading, and not a balance of 0; a negative balance (an overdraft) is one.
for (const bad of ["", null, undefined, "--1", "1e3", " 5", "5 ", "-"]) {
    if (merged([], [{ currency: "CNY", total_balance: bad }], 1000, 10000, 3600) !== null) fail("a bad amount was recorded", bad);
}

{
    const got = merged([], [{ currency: "CNY", total_balance: "-0.03" }], 1000, 10000, 3600);
    if (!got || got[0][2] !== -0.03) fail("a negative balance was not recorded", got);
}
console.log(failures ? `${failures} failures` : `ok: spent and merged hold on ${n} random series, 20000 random histories and 40 long runs`);
process.exit(failures ? 1 : 0);
