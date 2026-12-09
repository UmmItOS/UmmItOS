#!/usr/bin/env node
// check-workspace-tidy.mjs: the bar's "tidy workspaces" button: the plan it makes from what Hyprland reports,
// the Lua it sends back, and that it has no hotkey.
// Usage: node check-workspace-tidy.mjs   (exit 0 = holds)
import { readdirSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const file = "configs/quickshell/services/WorkspaceTidy.qml";
const plan = lift(file, ["plan"]);
const lua = lift(file, ["lua"]);
const whole = lift(file, ["whole"]);

let failures = 0;
function fail(what, detail) {
    if (failures++ < 10) console.log(`FAIL ${what}\n     ${detail}`);
}
const eq = (what, want, got) => JSON.stringify(want) === JSON.stringify(got) || fail(what, `want ${JSON.stringify(want)}\n     got  ${JSON.stringify(got)}`);

// A state: ws = [{id, monitor}], win = [{address, ws, monitor}], active = {ws, monitor, window}
const A = n => "0x" + (0xa0 + n).toString(16);
const st = (ws, win, active) => ({ ws: ws.map(([id, monitor = "M"]) => ({ id, monitor })), win: win.map(([n, w, monitor = "M"]) => ({ address: A(n), ws: w, monitor })), active });
const run = s => plan(s.ws.map(w => ({ ...w, windows: s.win.filter(x => x.ws === w.id).length })), s.win, s.active);

// Fixed cases.
let p = run(st([[1], [4], [7]], [[1, 1], [2, 4], [3, 7]], { ws: 4, monitor: "M", window: A(2) }));
eq("windows on 1, 4 and 7 move to 2 and 3", [{ address: A(2), to: 2 }, { address: A(3), to: 3 }], p.moves);
eq("the focus follows the window that had it", 2, p.focus);
eq("something to do", true, p.needed);
p = run(st([[1], [2]], [[1, 1], [2, 2]], { ws: 2, monitor: "M", window: A(2) }));
eq("already in order: nothing", [[], false], [p.moves, p.needed]);
p = run(st([[1], [2]], [[1, 1]], { ws: 2, monitor: "M", window: "" }));
eq("standing on an empty one: go to the nearest with a window", [[], 1, true], [p.moves, p.focus, p.needed]);
p = run(st([[3]], [], { ws: 3, monitor: "M", window: "" }));
eq("no windows anywhere: nothing to do", [[], 0, false], [p.moves, p.focus, p.needed]);
p = run(st([[2], [5, "N"], [6, "N"]], [[1, 2], [2, 5, "N"], [3, 6, "N"]], { ws: 2, monitor: "M", window: A(1) }));
eq("another monitor's workspaces are left alone and their numbers are not taken", [[{ address: A(1), to: 1 }], 1], [p.moves, p.focus]);
p = run(st([[1], [2, "N"], [3]], [[1, 3]], { ws: 3, monitor: "M", window: A(1) }));
eq("a number held by another monitor is skipped", [[{ address: A(1), to: 1 }], 1], [p.moves, p.focus]);
p = run(st([[2], [3, "N"], [4]], [[1, 4]], { ws: 4, monitor: "M", window: A(1) }));
eq("1 is free, 2 is ours but 3 is not", [[{ address: A(1), to: 1 }], 1], [p.moves, p.focus]);

// Quickshell may give an address with or without 0x.
eq("an address with no 0x gets one", ["0x55ae60", "0x55ae60", "", ""], [whole("55ae60"), whole("0x55ae60"), whole(""), whole(undefined)]);

// The Lua: only what is safe goes in.
eq("one move and the focus", 'hl.dispatch(hl.dsp.window.move({ workspace = 2, follow = false, window = "address:0xa1" }))\nhl.dispatch(hl.dsp.focus({ workspace = 2 }))', lua({ moves: [{ address: "0xa1", to: 2 }], focus: 2 }, 4));
eq("no focus change when already there", 'hl.dispatch(hl.dsp.window.move({ workspace = 1, follow = false, window = "address:0xa1" }))', lua({ moves: [{ address: "0xa1", to: 1 }], focus: 4 }, 4));
eq("an address that is not hex cancels it", "", lua({ moves: [{ address: '0x1" }))\nos.execute("x")--', to: 1 }, { address: "0xZZ", to: 1 }, { address: "", to: 1 }], focus: 0 }, 1));
eq("one bad move cancels all of it, even the focus change", "", lua({ moves: [{ address: "0xa1", to: 2 }, { address: "", to: 2 }], focus: 2 }, 4));
eq("an address Quickshell gives without 0x is made whole by the caller, never guessed here", "", lua({ moves: [{ address: "55ae60d5", to: 1 }], focus: 1 }, 4));
eq("a workspace that is not a small whole number cancels it", "", lua({ moves: [{ address: "0xa1", to: 0 }, { address: "0xa1", to: -3 }, { address: "0xa1", to: 1.5 }, { address: "0xa1", to: "2); x(" }, { address: "0xa1", to: 100000 }], focus: 0 }, 1));

// Random: every property on 20000 shapes.
let seed = 9;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
for (let i = 0; i < 20000; i++) {
    const ids = [...new Set(Array.from({ length: 1 + below(7) }, () => 1 + below(12)))];
    const monitors = ["M", "N"];
    const ws = ids.map(id => [id, monitors[below(4) === 0 ? 1 : 0]]);
    const win = Array.from({ length: below(9) }, (_, n) => { const w = ws[below(ws.length)]; return [n, w[0], w[1]]; });
    const mine = ws.filter(w => w[1] === "M");
    if (!mine.length) continue;
    const act = mine[below(mine.length)][0];
    const on = win.filter(w => w[1] === act);
    const s = st(ws, win, { ws: act, monitor: "M", window: on.length ? A(on[below(on.length)][0]) : "" });
    const r = run(s);
    const bad = m => fail(`random ${i}`, `${m}: ${JSON.stringify(s)} -> ${JSON.stringify(r)}`);
    // Apply it.
    const after = s.win.map(w => ({ ...w })); for (const m of r.moves) after.find(w => w.address === m.address).ws = m.to;
    const used = [...new Set(after.filter(w => w.monitor === "M").map(w => w.ws))].sort((a, b) => a - b);
    const taken = new Set(s.ws.filter(w => w.monitor !== "M").map(w => w.id));
    const wantIds = []; for (let n = 1; wantIds.length < used.length; n++) if (!taken.has(n)) wantIds.push(n);
    if (JSON.stringify(used) !== JSON.stringify(wantIds)) { bad("numbers are not the first free ones"); continue; }
    const before = s.win.filter(w => w.monitor === "M"), now = after.filter(w => w.monitor === "M");
    const sameGroup = before.every(a => before.every(b => (a.ws === b.ws) === (now.find(x => x.address === a.address).ws === now.find(x => x.address === b.address).ws)));
    const sameOrder = before.every(a => before.every(b => (a.ws < b.ws) === (now.find(x => x.address === a.address).ws < now.find(x => x.address === b.address).ws)));
    if (!sameGroup || !sameOrder) { bad("windows were split, joined or reordered"); continue; }
    if (s.win.filter(w => w.monitor !== "M").some(w => after.find(x => x.address === w.address).ws !== w.ws) || r.moves.some(m => s.win.find(w => w.address === m.address).monitor !== "M")) { bad("another monitor was touched"); continue; }
    if (r.moves.length !== new Set(r.moves.map(m => m.address)).size || r.moves.some(m => s.win.find(w => w.address === m.address).ws === m.to)) { bad("a window moved twice or to where it was"); continue; }
    if (used.length && !used.includes(r.focus)) { bad("the focus lands on an empty workspace"); continue; }
    if (s.active.window && r.focus !== after.find(w => w.address === s.active.window).ws) { bad("the focus left the window that had it"); continue; }
    if (!used.length && (r.focus !== 0 || r.needed)) { bad("nothing to tidy but it says there is"); continue; }
    // Again on the result: nothing to do.
    const ws2 = used.map(id => [id, "M"]).concat(s.ws.filter(w => w.monitor !== "M").map(w => [w.id, w.monitor]));
    const again = run(st(ws2, after.map(w => [Number(w.address) - 0xa0, w.ws, w.monitor]), { ws: r.focus || act, monitor: "M", window: s.active.window }));
    if (used.length && (again.moves.length || again.needed)) bad("a second press still has work");
}

// No hotkey: nothing in the Hyprland config or the shell's global shortcuts mentions it.
const hits = [];
(function walk(d) {
    for (const n of readdirSync(d)) {
        const p = join(d, n);
        if (statSync(p).isDirectory()) walk(p);
        else if (/\.lua$/.test(n) && /tidy/i.test(readFileSync(p, "utf8"))) hits.push(p.slice(repo.length));
    }
})(repo + "configs/hypr");
eq("no Hyprland bind for tidying", [], hits);
const shell = readFileSync(repo + "configs/quickshell/shell.qml", "utf8");
eq("no global shortcut for tidying", false, /GlobalShortcut[\s\S]{0,200}[Tt]idy/.test(shell));
eq("the button is in the bar", true, /WorkspaceTidy/.test(readFileSync(repo + "configs/quickshell/bar/Bar.qml", "utf8")));

if (failures) {
    console.log(`${failures} failures`);
    process.exit(1);
}
console.log("ok: the plan renumbers without splitting, joining or reordering, never touches another monitor and is idempotent on 20000 random shapes; the Lua takes only safe input; no hotkey");
