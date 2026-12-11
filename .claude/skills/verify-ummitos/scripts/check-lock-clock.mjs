#!/usr/bin/env node
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const src = readFileSync(repo + "configs/quickshell/lock/LockContent.qml", "utf8");
let bad = 0;
const fail = msg => { bad++; console.log("FAIL " + msg); };

const clock = src.match(/SystemClock\s*\{\s*id:\s*clock/);
if (!clock) fail("LockContent has no SystemClock with id clock");

const block = src.match(/Connections\s*\{(?:(?!Connections)[\s\S])*?target:\s*Wake\b[\s\S]*?\n {8}\}/);
const wake = block && block[0].match(/function\s+onWoke\(\)[^{]*\{([^}]*)\}/);
if (!wake) fail("no Connections to Wake with onWoke");
else if (!/clock\.enabled\s*=\s*false;\s*clock\.enabled\s*=\s*true/.test(wake[1])) fail("onWoke must turn clock.enabled off and on again");

const other = [...src.matchAll(/new Date\(|Qt\.formatDateTime\(\s*new Date/g)];
if (other.length) fail(`${other.length} place(s) in LockContent read the time without the clock`);

if (bad) process.exit(1);
console.log("ok: the lock's clock is read again on waking, and it is the only source of the time on the lock");
