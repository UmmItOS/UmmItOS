#!/usr/bin/env node
// check-claude.mjs: ClaudeUsage.view(), what the card shows from stored readings, on fixed and random input.
// Usage: node check-claude.mjs [file]   (exit 0 = holds)
import { relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const file = process.argv[2] ? relative(repo, resolve(process.argv[2])) : "configs/quickshell/services/ClaudeUsage.qml";
const view = lift(file, ["view"]);
const face = lift(file, ["face"]);
const noneAt = lift(file, ["noneAt"]);

let failures = 0;
function eq(what, want, got) {
    if (JSON.stringify(want) !== JSON.stringify(got) && failures++ < 8)
        console.log(`FAIL ${what}\n     want ${JSON.stringify(want)}\n     got  ${JSON.stringify(got)}`);
}
const r = (win, pct, resets, at) => ({ win, pct, resets, at });
const e = (pct, resets, at, reset) => ({ pct, resets, at, reset });

eq("no rows", { five: null, week: null }, view([], 1000));
eq("one window", { five: e(23.5, 5000, 900, false), week: null }, view([r("five", 23.5, 5000, 900)], 1000));
eq("newest wins, whatever the order", e(30, 5000, 950, false), view([r("five", 30, 5000, 950), r("five", 20, 5000, 900)], 1000).five);
eq("same second: the later row wins", e(31, 5000, 950, false), view([r("five", 30, 5000, 950), r("five", 31, 5000, 950)], 1000).five);
// Seen on a real account: usage cannot fall inside a window, so a lower number is a window with old news.
eq("a lower number in the same window is stale", e(90, 5000, 960, false), view([r("five", 90, 5000, 950), r("five", 2, 5000, 960)], 1000).five);
eq("a new window starts over", e(3, 23000, 960, false), view([r("five", 90, 5000, 950), r("five", 3, 23000, 960)], 1000).five);
eq("a late report of an old window is ignored", e(3, 23000, 950, false), view([r("five", 3, 23000, 950), r("five", 90, 5000, 960)], 1000).five);
eq("just before the reset", e(80, 1001, 900, false), view([r("five", 80, 1001, 900)], 1000).five);
eq("at the reset it is 0", e(0, 1000, 900, true), view([r("five", 80, 1000, 900)], 1000).five);
eq("long after the reset", e(0, 1000, 900, true), view([r("week", 80, 1000, 900)], 99999999).week);
eq("a reading from the future is ignored", e(10, 5000, 900, false), view([r("five", 10, 5000, 900), r("five", 99, 5000, 2000)], 1000).five);
eq("a little clock skew is fine", e(11, 5000, 1030, false), view([r("five", 11, 5000, 1030)], 1000).five);
eq("exactly a minute ahead still counts", 7, view([r("five", 7, 5000, 1060)], 1000).five.pct);
eq("more than a minute ahead does not", null, view([r("five", 7, 5000, 1061)], 1000).five);
eq("zero is a reading, not nothing", e(0, 5000, 900, false), view([r("five", 0, 5000, 900)], 1000).five);
eq("one window junk, the other kept", 4, view([r("five", "x", 5000, 900), r("week", 4, 5000, 900)], 1000).week.pct);
eq("over 100 is capped", 100, view([r("five", 140, 5000, 900)], 1000).five.pct);
eq("junk rows are ignored", { five: null, week: null },
    view([r("year", 5, 5000, 900), r("five", NaN, 5000, 900), r("five", 5, null, 900), r("week", "7", 5000, 900), r("week", -1, 5000, 900), null], 1000));

// Which face the card wears: (looked yet, Claude Code here, newest reply without limits, setup problem, newest number).
eq("before it has looked, say nothing yet", "wait", face(false, false, 0, "", 0));
eq("nor with old numbers", "wait", face(false, false, 950, "", 900));
eq("no Claude Code: say so", "absent", face(true, false, 0, "", 0));
eq("no Claude Code beats everything else", "absent", face(true, false, 950, "x", 900));
eq("a reply without limits, nothing else", "other", face(true, true, 950, "", 0));
eq("a reply without limits after the numbers", "other", face(true, true, 950, "", 900));
eq("numbers after it win", "numbers", face(true, true, 950, "", 960));
eq("it comes before a setup problem", "other", face(true, true, 950, "x", 0));
eq("a setup problem is said", "problem", face(true, true, 0, "x", 900));
eq("installed, nothing yet", "empty", face(true, true, 0, "", 0));
eq("numbers", "numbers", face(true, true, 0, "", 900));

eq("no such reply", 0, noneAt([r("five", 5, 5000, 900)], 1000));
eq("the newest one", 950, noneAt([r("none", 9, 0, 950), r("none", 4, 0, 900)], 1000));
eq("one from the future is ignored", 900, noneAt([r("none", 9, 0, 900), r("none", 4, 0, 2000), null], 1000));
eq("such a reply is no number", { five: null, week: null }, view([r("none", 9, 0, 900)], 1000));

// Random: against a plain reference.
let seed = 11;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
for (let i = 0; i < 20000; i++) {
    const now = 100000 + below(1000);
    // Few reset times, so rows often share a window.
    const rows = Array.from({ length: below(8) }, () => r(["five", "week"][below(2)], below(130), now - 200 + 150 * below(4), now - 400 + below(600)));
    const want = {};
    for (const win of ["five", "week"]) {
        const seen = rows.filter(x => x.win === win && x.at <= now + 60);
        const resets = Math.max(...seen.map(x => x.resets));
        const same = seen.filter(x => x.resets === resets);
        want[win] = seen.length === 0 ? null : e(now >= resets ? 0 : Math.min(Math.max(...same.map(x => x.pct)), 100), resets, Math.max(...same.map(x => x.at)), now >= resets);
    }
    const before = JSON.stringify(rows);
    eq(`random ${i} ${before} now=${now}`, want, view(rows, now));
    eq("rows are left as they were", before, JSON.stringify(rows));
}

if (failures) {
    console.log(`${failures} failures`);
    process.exit(1);
}
console.log("ok: view holds on the fixed cases and 20000 random series; face and noneAt on theirs");
