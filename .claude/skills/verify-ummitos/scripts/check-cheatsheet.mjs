#!/usr/bin/env node
// check-cheatsheet.mjs: the cheat sheet lists what a person presses, in the shell's one border style.
// Usage: node check-cheatsheet.mjs   (exit 0 = holds)
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const read = f => readFileSync(repo + f, "utf8");
let bad = 0;
const fail = msg => { bad++; console.log("FAIL " + msg); };

// A release bind is not something a person presses: it only reads "Alt" with no key.
const state = { groups: [], order: ["Shell", "Apps", "Window", "Workspace", "Utilities", "Media"] };
const build = lift("configs/quickshell/cheatsheet/Cheatsheet.qml", ["split", "keysOf", "build"], { state });
const bind = (description, modmask, key, release) => ({ has_description: true, description, modmask, key, release });
build([bind("Shell: Window switcher (next)", 8, "Tab", false), bind("Shell: Release Alt to pick the switcher window", 8, "Alt_L", true), bind("Shell: Release the right Alt to pick the switcher window", 8, "Alt_R", true)]);
const rows = state.groups.flatMap(g => g.rows.map(r => r.description));
if (rows.length !== 1 || rows[0] !== "Window switcher (next)") fail(`only the press shows, got ${JSON.stringify(rows)}`);

const win = read("configs/quickshell/cheatsheet/CheatsheetWindow.qml");
const th = read("configs/quickshell/Theme.qml");
if (/Theme\.ring\b/.test(win) || /property list<color> ring:/.test(th)) fail("the dark Theme.ring is gone: the cheat sheet draws Hyprland's own border colours");
if (!/Theme\.hyprBorder\.active/.test(win)) fail("the cheat sheet's ring must use Theme.hyprBorder.active");
const title = win.match(/text:\s*I18n\.t\(group\.modelData\.title\)\s*\n\s*color:\s*([^\n]+)/);
if (!title || /accent/.test(title[1])) fail("group titles are neutral: the accent means chosen, nothing else");

if (bad) process.exit(1);
console.log("ok: the cheat sheet hides release binds, draws Hyprland's border colours and keeps its titles neutral");
