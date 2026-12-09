#!/usr/bin/env node
// check-lock-clock.mjs: the lock's clock is read again when the laptop wakes.
// Quickshell's SystemClock waits on a monotonic timer (core/clock.cpp), which stands still in sleep, so a clock left running
// across a suspend shows the time it went to sleep until its next tick, up to a minute: the lock is up the whole time.
// Usage: node check-lock-clock.mjs   (exit 0 = holds)
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const src = readFileSync(repo + "configs/quickshell/lock/LockContent.qml", "utf8");
let bad = 0;
const fail = msg => { bad++; console.log("FAIL " + msg); };

const clock = src.match(/SystemClock\s*\{\s*id:\s*clock/);
if (!clock) fail("LockContent has no SystemClock with id clock");

// Turning it off and on makes SystemClock::update() read the wall clock again.
// The repo writes the handler first and `target` last.
const block = src.match(/Connections\s*\{(?:(?!Connections)[\s\S])*?target:\s*Wake\b[\s\S]*?\n {8}\}/);
const wake = block && block[0].match(/function\s+onWoke\(\)[^{]*\{([^}]*)\}/);
if (!wake) fail("no Connections to Wake with onWoke");
else if (!/clock\.enabled\s*=\s*false;\s*clock\.enabled\s*=\s*true/.test(wake[1])) fail("onWoke must turn clock.enabled off and on again");

// Every text of the lock's time comes from that one clock, so no second source can disagree with it.
const other = [...src.matchAll(/new Date\(|Qt\.formatDateTime\(\s*new Date/g)];
if (other.length) fail(`${other.length} place(s) in LockContent read the time without the clock`);

if (bad) process.exit(1);
console.log("ok: the lock's clock is read again on waking, and it is the only source of the time on the lock");
