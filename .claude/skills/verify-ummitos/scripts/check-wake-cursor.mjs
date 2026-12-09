#!/usr/bin/env node
// check-wake-cursor.mjs: after waking, the shell has Hyprland place the pointer where it already is.
// Hyprland does not touch a cursor plane while its output is in DPMS off (PointerManager.cpp, updateCursorBackend),
// so the first frames after waking can show the old cursor image beside the real one until the pointer is next updated.
// Usage: node check-wake-cursor.mjs   (exit 0 = holds)
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const file = "configs/quickshell/wake/Wake.qml";
const nudge = lift(file, ["nudge"]);
let bad = 0;
const eq = (name, want, got) => {
    if (JSON.stringify(want) === JSON.stringify(got)) return;
    bad++;
    console.log(`FAIL ${name}\n     want ${JSON.stringify(want)}\n     got  ${JSON.stringify(got)}`);
};
const move = (x, y) => `hl.dispatch(hl.dsp.cursor.move({ x = ${x}, y = ${y} }))`;

eq("hyprctl cursorpos output", move(960, 540), nudge("960, 540\n"));
eq("no space after the comma", move(960, 540), nudge("960,540"));
eq("left of the origin is negative", move(-1280, 300), nudge("-1280, 300"));
eq("decimals are rounded", move(961, 540), nudge("960.6, 540.2"));
eq("an empty answer sends nothing", "", nudge(""));
eq("an error text sends nothing", "", nudge("error: no compositor"));
eq("one number sends nothing", "", nudge("960"));
eq("code in the answer sends nothing", "", nudge("1, 2}));os.execute('x')--"));

// The nudge runs after the screens are lit, from the wake itself.
const src = readFileSync(repo + file, "utf8");
if (!/hyprctl",\s*"cursorpos"/.test(src)) { bad++; console.log("FAIL Wake.qml never reads hyprctl cursorpos"); }
if (!/root\.woke\(\);|\bwoke\(\);/.test(src) || !/settle\.restart\(\)/.test(src)) { bad++; console.log("FAIL open_() must start the settle timer that runs the nudge"); }

if (bad) process.exit(1);
console.log("ok: the nudge puts the pointer back where it is, and sends nothing for text that is not a position");
