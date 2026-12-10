#!/usr/bin/env node
// check-switcher.mjs: Alt+Tab never stays open after Alt is up, and the carousel puts the chosen card in the middle.
// Usage: node check-switcher.mjs   (exit 0 = holds)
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

// Qt's own values, so the table is read the way the shell reads it.
const Qt = {
    Key_Escape: 0x01000000, Key_Tab: 0x01000001, Key_Backtab: 0x01000002, Key_Return: 0x01000004, Key_Enter: 0x01000005,
    Key_Left: 0x01000012, Key_Up: 0x01000013, Key_Right: 0x01000014, Key_Down: 0x01000015,
    Key_Shift: 0x01000020, Key_Control: 0x01000021, Key_Meta: 0x01000022, Key_Alt: 0x01000023, Key_AltGr: 0x01001103, Key_CapsLock: 0x01000024,
    Key_P: 0x50, Key_Space: 0x20, Key_A: 0x41,
    ShiftModifier: 0x02000000, ControlModifier: 0x04000000, AltModifier: 0x08000000, MetaModifier: 0x10000000,
};
const act = lift("configs/quickshell/switcher/Switcher.qml", ["act"], { stubs: { Qt } });
const ALT = Qt.AltModifier, SHIFT = Qt.ShiftModifier;
const key = (k, mods, pinned = false, columns = 3) => act(k, mods, pinned, columns);

// Alt held: the keys move the selection.
eq("Alt+Tab goes on", { step: 1, op: "" }, key(Qt.Key_Tab, ALT));
eq("Alt+Shift+Tab goes back", { step: -1, op: "" }, key(Qt.Key_Tab, ALT | SHIFT));
eq("Backtab goes back", { step: -1, op: "" }, key(Qt.Key_Backtab, ALT | SHIFT));
eq("Alt+Right", { step: 1, op: "" }, key(Qt.Key_Right, ALT));
eq("Alt+Left", { step: -1, op: "" }, key(Qt.Key_Left, ALT));
eq("Alt+Down moves a row", { step: 3, op: "" }, key(Qt.Key_Down, ALT, false, 3));
eq("Alt+Up moves a row back", { step: -4, op: "" }, key(Qt.Key_Up, ALT, false, 4));
eq("P pins", { step: 0, op: "pin" }, key(Qt.Key_P, ALT));
eq("Space pins", { step: 0, op: "pin" }, key(Qt.Key_Space, ALT));

// Alt is up but the window is still here: any other key lets go, so nothing stays open.
eq("a Tab after Alt is up closes it", { step: 0, op: "release" }, key(Qt.Key_Tab, 0));
eq("an arrow after Alt is up closes it", { step: 0, op: "release" }, key(Qt.Key_Right, 0));
eq("a letter after Alt is up closes it", { step: 0, op: "release" }, key(Qt.Key_A, 0));
eq("Ctrl is not Alt", { step: 0, op: "release" }, key(Qt.Key_Tab, Qt.ControlModifier));

// Enter and Escape always work, with or without Alt, pinned or not.
for (const pinned of [false, true]) for (const mods of [0, ALT]) {
    eq(`Escape closes (pinned ${pinned}, mods ${mods})`, { step: 0, op: "cancel" }, key(Qt.Key_Escape, mods, pinned));
    eq(`Return switches (pinned ${pinned}, mods ${mods})`, { step: 0, op: "commit" }, key(Qt.Key_Return, mods, pinned));
    eq(`Enter switches (pinned ${pinned}, mods ${mods})`, { step: 0, op: "commit" }, key(Qt.Key_Enter, mods, pinned));
}

// A modifier alone says nothing: pressing Shift for Shift+Tab must not close it.
for (const k of ["Key_Shift", "Key_Control", "Key_Meta", "Key_Alt", "Key_AltGr", "Key_CapsLock"])
    eq(`${k} alone does nothing`, { step: 0, op: "" }, key(Qt[k], 0));

// Pinned: no Alt is needed, the keys move.
eq("pinned: Tab goes on without Alt", { step: 1, op: "" }, key(Qt.Key_Tab, 0, true));
eq("pinned: Left goes back without Alt", { step: -1, op: "" }, key(Qt.Key_Left, 0, true));
eq("pinned: P unpins", { step: 0, op: "pin" }, key(Qt.Key_P, 0, true));
eq("pinned: a letter does nothing", { step: 0, op: "" }, key(Qt.Key_A, 0, true));

// The carousel: the chosen card ends up in the middle of the row.
const win = "configs/quickshell/switcher/SwitcherWindow.qml";
const shiftFor = lift(win, ["shiftFor"]);
const cell = 600, gap = 24, step = cell + gap;
for (const count of [1, 2, 3, 4, 7, 12])
    for (let i = 0; i < count; i++) {
        // The row is centred as a whole; a card's centre is at (i - (count - 1) / 2) * step from the row's middle.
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

// Static: what the carousel must and must not show.
const w = read(win);
if (!/opacity:\s*Switcher\.overviewing\s*\?/.test(w)) fail("the Keep open pill belongs to the overview only: Alt+Tab is already kept open");
if (!/Switcher\.act\(/.test(w)) fail("SwitcherWindow must read keys through Switcher.act");
// Hyprland sends a global shortcut's state, not "pressed": a release bind arrives as `released` (Actions::global passes m_passPressed),
// so a commit that listens only for onPressed never hears the real Alt release and the switcher stays open.
const sw = read("configs/quickshell/switcher/Switcher.qml");
const commit = sw.match(/GlobalShortcut\s*\{([^}]*?)name:\s*"switcherCommit"/s);
if (!commit) fail("Switcher.qml has no GlobalShortcut named switcherCommit");
else if (!/onReleased:\s*root\.release\(\)/.test(commit[1])) fail("switcherCommit must run release() on onReleased, which is what a real Alt release sends");
for (const name of ["switcherNext", "switcherPrev"]) {
    const m = sw.match(new RegExp(`GlobalShortcut\\s*\\{([^}]*?)name:\\s*"${name}"`, "s"));
    if (!m || !/onPressed:/.test(m[1])) fail(`${name} must still step on onPressed`);
}
// Alt+Tab opens and stays: it does not depend on the Alt release, and it starts from the workspace the shell last knew, not Hyprland's cached one.
const stepFn = sw.match(/function step\([^)]*\): void \{([\s\S]*?)\n    \}/);
if (!stepFn || !/pinned\s*=\s*true/.test(stepFn[1])) fail("step() must pin when it opens, so Alt+Tab stays open");
if (!stepFn || !/currentId/.test(stepFn[1]) || /indexOf\(Hyprland\.focusedWorkspace\)/.test(stepFn[1])) fail("step() must start from currentId, not the cached Hyprland.focusedWorkspace");
if (!/currentId\s*=\s*target\.id/.test(sw)) fail("commit() must remember the workspace it went to");
// Colour: the accent means "chosen" and nothing else; the others recede by darkening, not by fading into the blurred desktop.
const sub = w.match(/text: \{\s*const ws = caption\.ws;[\s\S]*?\n\s*color:\s*([^\n]+)/);
if (!sub || /accent/.test(sub[1])) fail("the window-count subtitle must not use the accent");
if (/color:\s*current\s*\?\s*Theme\.accent/.test(w)) fail("the current dot must not use the accent");
if (/opacity:\s*grid\.strip\s*\?\s*win\.levelFor/.test(w)) fail("side cards must stay opaque and darken with a veil, not fade");
if (!/Theme\.switcher\.veil/.test(w)) fail("side cards need the veil token");
if (!/shadowEnabled:\s*Switcher\.overviewing/.test(w)) fail("the strip has no accent glow: its ring is Hyprland's border colour");
if (/Theme\.shade\.deep/.test(w)) fail("the backdrop keeps its original depth (shade.heavy)");
if (!/Theme\.shade\.stage/.test(w)) fail("the strip needs a dark stage behind the preview");
if (/I18n\.t\("Pinned  ·  Enter to switch/.test(w) && !/overviewing\s*\?\s*I18n\.t\("Pinned/.test(w)) fail("Alt+Tab's hint must not say Pinned");
const th = read("configs/quickshell/Theme.qml");
for (const t of ["veil"]) if (!new RegExp(`property real ${t}:`).test(th)) fail(`Theme.switcher.${t} missing`);
for (const t of ["stage"]) if (!new RegExp(`property real ${t}:`).test(th)) fail(`Theme.shade.${t} missing`);
// The card's ring is Hyprland's own border: same colours and width as appearance.lua, so it cannot drift.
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
console.log("ok: Alt+Tab opens pinned and starts from currentId, the unpinned key table holds, and the carousel centres the chosen card");
