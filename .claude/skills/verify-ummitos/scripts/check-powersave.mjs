#!/usr/bin/env node
// check-powersave.mjs: when the shell turns its animations off, and that turning them off breaks nothing.
// Usage: node check-powersave.mjs   (exit 0 = holds)
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const qml = repo + "configs/quickshell/";
let failures = 0;
function fail(what, detail) {
    if (failures++ < 12) console.log(`FAIL ${what}\n     ${detail}`);
}
const eq = (what, want, got) => JSON.stringify(want) === JSON.stringify(got) || fail(what, `want ${JSON.stringify(want)}, got ${JSON.stringify(got)}`);

// decide(present, onBattery, pct 0..1, limit percent, was): in at below the limit, out again 5 points above it.
const decide = lift("configs/quickshell/services/PowerSave.qml", ["decide"], { stubs: { Theme: { powerSave: { margin: 5 } } } });

eq("off", false, decide(true, true, 0.1, 0, false));
eq("off stays off however low", false, decide(true, true, 0.01, 0, true));
eq("below the limit on battery", true, decide(true, true, 0.39, 40, false));
eq("exactly at the limit is not below", false, decide(true, true, 0.4, 40, false));
eq("a float that rounds to the limit is at it", false, decide(true, true, 0.4000000001, 40, false));
eq("plugged in", false, decide(true, false, 0.1, 40, true));
eq("no battery", false, decide(false, true, 0.1, 40, true));
eq("inside the band, was on, stays on", true, decide(true, true, 0.42, 40, true));
eq("inside the band, was off, stays off", false, decide(true, true, 0.42, 40, false));
eq("five above leaves", false, decide(true, true, 0.45, 40, true));
eq("just under five above stays", true, decide(true, true, 0.44, 40, true));
eq("a lower limit takes effect at once", false, decide(true, true, 0.3, 20, true));

let seed = 3;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
for (let i = 0; i < 20000; i++) {
    const present = below(8) !== 0, plugged = below(4) === 0, limit = [0, 20, 30, 40][below(4)];
    let was = below(2) === 0;
    for (let step = 0; step < 12; step++) {
        const pct = below(1001) / 1000;
        const p = Math.round(pct * 100);
        const now = decide(present, !plugged, pct, limit, was);
        const want = !present || plugged || limit === 0 ? false : p < limit ? true : p >= limit + 5 ? false : was;
        if (now !== want) { fail(`random ${i}`, `present=${present} plugged=${plugged} pct=${pct} limit=${limit} was=${was}: want ${want}, got ${now}`); break; }
        was = now;
    }
}

// What turning animations off must not touch: waits, and sums that divide by a time.
const files = [];
(function walk(d) {
    for (const n of readdirSync(d)) {
        const p = join(d, n);
        if (statSync(p).isDirectory()) walk(p);
        else if (n.endsWith(".qml")) files.push(p);
    }
})(qml);
const animated = "(?:small|normal|extraLarge|expressive[A-Za-z]+)";
for (const file of files) {
    const rel = file.slice(repo.length);
    const lines = readFileSync(file, "utf8").split("\n");
    lines.forEach((line, i) => {
        const at = `${rel}:${i + 1}`;
        if (new RegExp(`/ *\\(?[A-Za-z.]*Theme\\.duration\\.${animated}\\b`).test(line))
            fail("a division by a time that can be 0", `${at}: ${line.trim()}`);
        const t = /^\s*interval: *(.*)$/.exec(line);
        if (t && /Theme\.duration\.(extraLarge|normal)\b/.test(t[1]))
            fail("a wait on a time that can be 0", `${at}: ${line.trim()}`);
        if (t && /^Theme\.duration\.small$/.test(t[1].trim()))
            fail("a wait on a time that can be 0", `${at}: ${line.trim()}`);
        if (line.includes("Animation.Infinite")) {
            const block = lines.slice(Math.max(0, i - 8), i + 8).join("\n");
            // The lock's alarm is a warning, not decoration; it says so with calm-exempt.
            if (!/running:[^\n]*!Theme\.calm/.test(block) && !block.includes("calm-exempt"))
                fail("a loop that keeps going when animations are off", `${at}: add !Theme.calm to its running`);
        }
    });
}

if (failures) {
    console.log(`${failures} failures`);
    process.exit(1);
}
console.log("ok: decide holds on 20000 random battery runs; no wait or division depends on a time that can be 0; every loop stops");
