#!/usr/bin/env node
// check-powersave.mjs: when the shell turns its animations off, and that turning them off breaks nothing.
// Usage: node check-powersave.mjs   (exit 0 = holds)
import { spawnSync } from "node:child_process";
import { mkdtempSync, mkdirSync, readdirSync, readFileSync, rmSync, statSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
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
const stubs = { Theme: { powerSave: { margin: 5, cooldown: 10 } } };
const decide = lift("configs/quickshell/services/PowerSave.qml", ["decide"], { stubs });
const decideHot = lift("configs/quickshell/services/PowerSave.qml", ["decideHot"], { stubs });
const blurPlan = lift("configs/quickshell/services/PowerSave.qml", ["blurPlan"]);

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

// decideHot(temp in C, limit, was): in at the limit, out again 10 below it.
eq("hot off", false, decideHot(95, 0, true));
eq("no reading", false, decideHot(NaN, 85, true));
eq("at the limit", true, decideHot(85, 85, false));
eq("just under, was off", false, decideHot(84, 85, false));
eq("in the band, was on", true, decideHot(80, 85, true));
eq("ten below leaves", false, decideHot(75, 85, true));
eq("nine below stays", true, decideHot(76, 85, true));
for (let i = 0; i < 20000; i++) {
    const limit = [0, 50, 60, 70, 85][below(5)];
    let was = below(2) === 0;
    for (let step = 0; step < 12; step++) {
        const t = below(8) === 0 ? NaN : 30 + below(7000) / 100;
        const now = decideHot(t, limit, was);
        const want = limit === 0 || Number.isNaN(t) ? false : t >= limit ? true : t <= limit - 10 ? false : was;
        if (now !== want) { fail(`hot random ${i}`, `t=${t} limit=${limit} was=${was}: want ${want}, got ${now}`); break; }
        was = now;
    }
}

// The heat choices must be the same on the page, in what is read back from the file, and the default must be one.
const settingsQml = readFileSync(qml + "settings/Settings.qml", "utf8"), miscQml = readFileSync(qml + "settings/MiscPage.qml", "utf8");
const listIn = (text, re) => { const m = re.exec(text); return m ? JSON.parse(m[1].replace(/ /g, "")) : null; };
const accepted = listIn(settingsQml, /powerhot="\) && (\[[^\]]*\])\.includes/);
const offered = listIn(miscQml, /Settings\.setPowerSaveHot[\s\S]*?values: (\[[^\]]*\])/);
const chosen = Number(/property int powerSaveHot: (\d+)/.exec(settingsQml)?.[1]);
eq("the heat choices on the page are the ones accepted from the file", accepted, offered);
eq("the heat choices", [0, 50, 60, 70, 85], accepted);
eq("the default heat limit is one of them, and not so low that rest trips it", [true, true], [accepted?.includes(chosen), chosen >= 70]);

// blurPlan(active, blurIsOn, markerExists): what to do to Hyprland's blur. Only ever undo what we did.
eq("saving, blur on, nothing done yet: turn it off", "off", blurPlan(true, true, false));
eq("saving, blur already off by the user: leave it", "none", blurPlan(true, false, false));
eq("saving, already turned off by us", "none", blurPlan(true, false, true));
eq("saving ended, we turned it off: turn it back on", "on", blurPlan(false, false, true));
eq("saving ended, nothing of ours: leave it", "none", blurPlan(false, true, false));
eq("saving ended, the user's own off stays", "none", blurPlan(false, false, false));

// Who must stop when saving: the frame counter, the spectrum, and the spectrum's frame rate.
const read = f => readFileSync(qml + f, "utf8");
const fps = read("desktop/FpsMeter.qml");
if (!/FrameAnimation \{[^}]*running: Settings\.fpsActive/.test(fps)) fail("the frame counter's redraw loop", "desktop/FpsMeter.qml: FrameAnimation must run only on Settings.fpsActive");
if ((fps.match(/Settings\.fpsShow/g) ?? []).length > 2) fail("the frame counter", "desktop/FpsMeter.qml: use Settings.fpsActive, not fpsShow, for what it draws and counts");
for (const f of ["services/Cava.qml", "services/MicCava.qml"])
    if (!/readonly property bool running:[^\n]*!Theme\.powerSaving/.test(read(f))) fail("the spectrum", `${f}: running must include !Theme.powerSaving`);
const cava = /framerate = \$\{([^}]+)\}|framerate = (\d+)/.exec(read("services/Cava.qml"));
if (!cava || cava[2] || !/Theme\.cava\.framerate/.test(cava[1])) fail("the spectrum's frame rate", "services/Cava.qml: framerate must be Theme.cava.framerate");

// The health check says when something that costs CPU is on.
function doctor(fpsOn) {
    const home = mkdtempSync(join(tmpdir(), "ps-doctor-"));
    mkdirSync(home + "/.config/ummitos", { recursive: true });
    mkdirSync(home + "/.config/quickshell", { recursive: true });
    // Linked to this checkout, as on a machine that updates with git pull, so the repository is found.
    symlinkSync(repo + "configs/quickshell", home + "/.config/quickshell/ummitos");
    writeFileSync(home + "/.config/ummitos/desktop.conf", `fps=${fpsOn ? 1 : 0}\n`);
    const r = spawnSync("bash", [repo + "script/misc/doctor.sh"], { env: { PATH: process.env.PATH, HOME: home, XDG_CONFIG_HOME: home + "/.config", XDG_STATE_HOME: home + "/state" }, encoding: "utf8", timeout: 60000 });
    rmSync(home, { recursive: true, force: true });
    return (r.stdout ?? "").split("\n").filter(l => l.split("\t")[1] === "Performance");
}
const on = doctor(true), off = doctor(false);
eq("fps on: a warning about it", true, on.length === 1 && on[0].startsWith("warn\tPerformance\tFPS counter\t"));
eq("fps off: nothing to warn about", true, off.length === 1 && off[0].startsWith("ok\tPerformance\t"));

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
console.log("ok: both decisions hold on 20000 random runs, the blur plan and its users are right, no wait or division depends on a time that can be 0, every loop stops");
