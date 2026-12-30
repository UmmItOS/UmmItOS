#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const read = f => readFileSync(repo + f, "utf8");
let bad = 0;
const eq = (name, want, got) => {
    if (JSON.stringify(want) === JSON.stringify(got)) return;
    bad++;
    console.log(`FAIL ${name}\n     want ${JSON.stringify(want)}\n     got  ${JSON.stringify(got)}`);
};
const fail = msg => { bad++; console.log("FAIL " + msg); };

const Qt = {
    Key_Escape: 0x01000000, Key_Tab: 0x01000001, Key_Backtab: 0x01000002, Key_Return: 0x01000004, Key_Enter: 0x01000005,
    Key_Left: 0x01000012, Key_Up: 0x01000013, Key_Right: 0x01000014, Key_Down: 0x01000015,
    Key_Shift: 0x01000020, Key_Control: 0x01000021, Key_Meta: 0x01000022, Key_Alt: 0x01000023, Key_AltGr: 0x01001103, Key_CapsLock: 0x01000024,
    Key_P: 0x50, Key_Space: 0x20, Key_A: 0x41,
    ShiftModifier: 0x02000000, ControlModifier: 0x04000000, AltModifier: 0x08000000, MetaModifier: 0x10000000,
};
const act = lift("configs/quickshell/switcher/Switcher.qml", ["act"], { stubs: { Qt } });
const ALT = Qt.AltModifier, SHIFT = Qt.ShiftModifier;
const key = (k, mods, pinned = false) => act(k, mods, pinned);

eq("Alt+Tab goes on", { step: 1, op: "" }, key(Qt.Key_Tab, ALT));
eq("Alt+Shift+Tab goes back", { step: -1, op: "" }, key(Qt.Key_Tab, ALT | SHIFT));
eq("Backtab goes back", { step: -1, op: "" }, key(Qt.Key_Backtab, ALT | SHIFT));
eq("Alt+Right", { step: 1, op: "" }, key(Qt.Key_Right, ALT));
eq("Alt+Left", { step: -1, op: "" }, key(Qt.Key_Left, ALT));
eq("Alt+Down goes on", { step: 1, op: "" }, key(Qt.Key_Down, ALT));
eq("Alt+Up goes back", { step: -1, op: "" }, key(Qt.Key_Up, ALT));
eq("P pins", { step: 0, op: "pin" }, key(Qt.Key_P, ALT));
eq("Space pins", { step: 0, op: "pin" }, key(Qt.Key_Space, ALT));

eq("a Tab after Alt is up closes it", { step: 0, op: "release" }, key(Qt.Key_Tab, 0));
eq("an arrow after Alt is up closes it", { step: 0, op: "release" }, key(Qt.Key_Right, 0));
eq("a letter after Alt is up closes it", { step: 0, op: "release" }, key(Qt.Key_A, 0));
eq("Ctrl is not Alt", { step: 0, op: "release" }, key(Qt.Key_Tab, Qt.ControlModifier));

for (const pinned of [false, true]) for (const mods of [0, ALT]) {
    eq(`Escape closes (pinned ${pinned}, mods ${mods})`, { step: 0, op: "cancel" }, key(Qt.Key_Escape, mods, pinned));
    eq(`Return switches (pinned ${pinned}, mods ${mods})`, { step: 0, op: "commit" }, key(Qt.Key_Return, mods, pinned));
    eq(`Enter switches (pinned ${pinned}, mods ${mods})`, { step: 0, op: "commit" }, key(Qt.Key_Enter, mods, pinned));
}

for (const k of ["Key_Shift", "Key_Control", "Key_Meta", "Key_Alt", "Key_AltGr", "Key_CapsLock"])
    eq(`${k} alone does nothing`, { step: 0, op: "" }, key(Qt[k], 0));

eq("pinned: Tab goes on without Alt", { step: 1, op: "" }, key(Qt.Key_Tab, 0, true));
eq("pinned: Left goes back without Alt", { step: -1, op: "" }, key(Qt.Key_Left, 0, true));
eq("pinned: P unpins", { step: 0, op: "pin" }, key(Qt.Key_P, 0, true));
eq("pinned: a letter does nothing", { step: 0, op: "" }, key(Qt.Key_A, 0, true));

const win = "configs/quickshell/switcher/SwitcherWindow.qml";
const shiftFor = lift(win, ["shiftFor"]);
const cell = 600, gap = 24, step = cell + gap;
for (const count of [1, 2, 3, 4, 7, 12])
    for (let i = 0; i < count; i++) {
        const centre = (i - (count - 1) / 2) * step + shiftFor(i, count, cell, gap);
        if (Math.abs(centre) > 1e-9) fail(`card ${i} of ${count} is ${centre}px off the middle`);
    }
eq("one card needs no shift", 0, shiftFor(0, 1, cell, gap));
eq("the first of three moves right by a step", step, shiftFor(0, 3, cell, gap));

const levelFor = lift(win, ["levelFor"]);
eq("the chosen card is whole", 1, levelFor(0, 0.4, 0.15));
eq("the next fades by a step", 0.6, levelFor(1, 0.4, 0.15));
eq("far cards stop at the floor", 0.15, levelFor(5, 0.4, 0.15));
eq("left and right alike", levelFor(-1, 0.4, 0.15), levelFor(1, 0.4, 0.15));

const visit = (names, state, ...args) => {
    const went = [];
    const s = { open: true, pinned: true, pointed: false, index: 0, currentId: 1, landingId: -1, ...state };
    s.workspaces = [1, 2, 3].map(id => ({ id, activate: () => went.push(id) }));
    try {
        lift("configs/quickshell/switcher/Switcher.qml", names, { state: s })(...args);
    } catch (e) {
        fail(e.message);
    }
    return { went, landing: s.landingId, open: s.open };
};
eq("a choice waits until the keyboard is given back", { went: [], landing: 3, open: false }, visit(["commit"], { index: 2 }));
eq("then it switches, once", { went: [3], landing: -1, open: false }, visit(["land"], { landingId: 3, open: false }));
eq("nothing chosen, nothing switched", { went: [], landing: -1, open: false }, visit(["land"], { open: false }));
eq("a click after pointing takes the marked card, not the one that slid under the pointer", 2, visit(["commit", "click"], { index: 1, pointed: true }, 2).landing);
eq("a click with a pointer that never moved takes the card under it", 3, visit(["commit", "click"], { index: 1 }, 2).landing);

const w = read(win);
if (!/holdsKeyboard:\s*scope\.Window\.active/.test(w) || !/onHoldsKeyboardChanged:[\s\S]{0,80}Switcher\.land\(\)/.test(w)) fail("SwitcherWindow must switch when the keyboard leaves it");
if (!/Behavior on at\b/.test(w) || !/x: win\.shiftFor\(strip\.at,/.test(w)) fail("the row must animate the card index, not pixels, or a late window size slides it on open");
if (!/Switcher\.act\(/.test(w)) fail("SwitcherWindow must read keys through Switcher.act");
const sw = read("configs/quickshell/switcher/Switcher.qml");
const commit = sw.match(/GlobalShortcut\s*\{([^}]*?)name:\s*"switcherCommit"/s);
if (!commit) fail("Switcher.qml has no GlobalShortcut named switcherCommit");
else if (!/onReleased:\s*root\.release\(\)/.test(commit[1])) fail("switcherCommit must run release() on onReleased, which is what a real Alt release sends");
for (const name of ["switcherNext", "switcherPrev"]) {
    const m = sw.match(new RegExp(`GlobalShortcut\\s*\\{([^}]*?)name:\\s*"${name}"`, "s"));
    if (!m || !/onPressed:/.test(m[1])) fail(`${name} must still step on onPressed`);
}
const stepFn = sw.match(/function step\([^)]*\): void \{([\s\S]*?)\n    \}/);
if (!stepFn || !/pinned\s*=\s*true/.test(stepFn[1])) fail("step() must pin when it opens, so Alt+Tab stays open");
if (!stepFn || !/currentId/.test(stepFn[1]) || /indexOf\(Hyprland\.focusedWorkspace\)/.test(stepFn[1])) fail("step() must start from currentId, not the cached Hyprland.focusedWorkspace");
if (!/currentId\s*=\s*target\.id/.test(sw)) fail("commit() must remember the workspace it went to");
const sub = w.match(/text: \{\s*const ws = caption\.ws;[\s\S]*?\n\s*color:\s*([^\n]+)/);
if (!sub || /accent/.test(sub[1])) fail("the window-count subtitle must not use the accent");
if (/color:\s*current\s*\?\s*Theme\.accent/.test(w)) fail("the current dot must not use the accent");
if (/opacity:\s*win\.levelFor/.test(w)) fail("side cards must stay opaque and darken with a veil, not fade");
if (!/Theme\.switcher\.veil/.test(w)) fail("side cards need the veil token");
if (/shadowEnabled/.test(w)) fail("the strip has no accent glow: its ring is Hyprland's border colour");
if (/Theme\.shade\.deep/.test(w)) fail("the backdrop keeps its original depth (shade.heavy)");
if (!/Theme\.shade\.stage/.test(w)) fail("the strip needs a dark stage behind the preview");
if (/I18n\.t\("Pinned/.test(w)) fail("Alt+Tab's hint must not say Pinned");
const th = read("configs/quickshell/Theme.qml");
for (const t of ["veil"]) if (!new RegExp(`property real ${t}:`).test(th)) fail(`Theme.switcher.${t} missing`);
for (const t of ["stage"]) if (!new RegExp(`property real ${t}:`).test(th)) fail(`Theme.shade.${t} missing`);
const look = read("configs/hypr/hyprland/appearance.lua");
const hex = x => x.map(c => c.replace(/^rgb\(|\)$/g, "").toLowerCase());
const lua = k => hex([...look.match(new RegExp(`\\b${k}\\s*=\\s*\\{\\s*colors\\s*=\\s*\\{([^}]*)\\}`))[1].matchAll(/"(rgb\([0-9a-f]{6}\))"/gi)].map(m => m[1]));
const qml = k => [...th.match(new RegExp(`\\b${k}:\\s*\\[([^\\]]*)\\]`))[1].matchAll(/"#([0-9a-f]{6})"/gi)].map(m => m[1].toLowerCase());
const eqArr = (n, x, y) => JSON.stringify(x) === JSON.stringify(y) || fail(`${n}: Theme ${x} differs from appearance.lua ${y}`);
eqArr("active border colours", qml("active"), lua("active_border"));
eqArr("inactive border colours", qml("inactive"), lua("inactive_border"));
const bw = Number(look.match(/border_size\s*=\s*(\d+)/)[1]);
if (Number(th.match(/hyprBorder[\s\S]*?width:\s*(\d+)/)[1]) !== bw) fail("the ring's width must be Hyprland's border_size");
if (!/Theme\.hyprBorder/.test(w)) fail("SwitcherWindow must draw the ring from Theme.hyprBorder");
const binds = read("configs/hypr/hyprland/shortcuts.lua");
if (!/ALT \+ Alt_R"[^)]*switcherCommit/s.test(binds)) fail("shortcuts.lua must also commit on the right Alt's release");

if (bad) process.exit(1);
console.log("ok: Alt+Tab opens pinned and starts from currentId, switches only after giving the keyboard back, the unpinned key table holds, and the carousel centres the chosen card");
