#!/usr/bin/env node
// check-claude-ds.mjs: ClaudeProfile.parse(), compose(), problem() and choices(), what Settings writes into claude-ds.conf.
// Usage: node check-claude-ds.mjs [file]   (exit 0 = holds)
import { relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const file = process.argv[2] ? relative(repo, resolve(process.argv[2])) : "configs/quickshell/services/ClaudeProfile.qml";
const parse = lift(file, ["parse"]);
const compose = lift(file, ["compose"]);
const problem = lift(file, ["problem"]);
const choices = lift(file, ["choices"]);

let failures = 0;
function eq(what, want, got) {
    if (JSON.stringify(want) !== JSON.stringify(got) && failures++ < 8)
        console.log(`FAIL ${what}\n     want ${JSON.stringify(want)}\n     got  ${JSON.stringify(got)}`);
}

eq("empty", {}, parse(""));
eq("lines, comments, quotes, CR", { A: "1", B: "two words", C: "x=y" }, parse('# c\n\nA=1\r\nB="two words"\nC=x=y\njunk\n'));
eq("a later line wins", { A: "2" }, parse("A=1\nA=2\n"));
eq("replaces in place and keeps the rest", "# keep\nA=9\nOTHER=1\n", compose("# keep\nA=1\nOTHER=1\n", { A: "9" }));
eq("appends what is missing", "A=1\nB=2\n", compose("A=1\n", { B: "2" }));
eq("an empty value removes the line", "B=2\n", compose("A=1\nB=2\n", { A: "" }));
eq("repeated lines become one", "A=3\nB=2\n", compose("A=1\nB=2\nA=2\n", { A: "3" }));
eq("from nothing", "A=1\n", compose("", { A: "1" }));
eq("dollar signs in a value stay as they are", "A=$&$1\n", compose("A=0\n", { A: "$&$1" }));

for (const [key, value] of [["ANTHROPIC_BASE_URL", "https://api.deepseek.com/anthropic"], ["ANTHROPIC_AUTH_TOKEN", "sk-abc.DEF_1-2"], ["ANTHROPIC_MODEL", "deepseek-flash[1m]"], ["CLAUDE_CODE_AUTO_COMPACT_WINDOW", "786432"], ["CLAUDE_CODE_EFFORT_LEVEL", "max"]])
    eq(`accepts ${key}`, "", problem(key, value));
for (const [key, value] of [["ANTHROPIC_BASE_URL", "http://x.test"], ["ANTHROPIC_BASE_URL", "https://"], ["ANTHROPIC_BASE_URL", "https://a b"], ["ANTHROPIC_AUTH_TOKEN", "short"], ["ANTHROPIC_AUTH_TOKEN", "has space in it"], ["ANTHROPIC_MODEL", "a\nPATH=/x"], ["ANTHROPIC_MODEL", 'a"b'], ["ANTHROPIC_MODEL", ""], ["CLAUDE_CODE_AUTO_COMPACT_WINDOW", "12k"], ["CLAUDE_CODE_AUTO_COMPACT_WINDOW", "0"]])
    eq(`refuses ${key}=${JSON.stringify(value)}`, true, problem(key, value) !== "");

eq("the known models", ["a", "b"], choices(["a", "b"], "a"));
eq("a model typed into the file stays offered", ["a", "b", "mine"], choices(["a", "b"], "mine"));
eq("nothing saved adds nothing", ["a", "b"], choices(["a", "b"], ""));
const known = ["a", "b"];
choices(known, "c");
eq("the list is not changed", ["a", "b"], known);

// Random: what compose writes, parse reads back.
let seed = 5;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
const word = () => Array.from({ length: 1 + below(6) }, () => "ab=[]$#.-"[below(9)]).join("");
for (let i = 0; i < 5000; i++) {
    let text = "";
    const want = {};
    for (let step = 0; step < 6; step++) {
        const key = "KEY" + below(4);
        const value = below(5) === 0 ? "" : word();
        text = compose(text, { [key]: value });
        if (value === "") delete want[key];
        else want[key] = value;
    }
    const got = parse(text);
    eq(`round trip ${i} ${JSON.stringify(text)}`, Object.keys(want).sort().map(k => [k, want[k]]), Object.keys(got).sort().map(k => [k, got[k]]));
}

if (failures) {
    console.log(`${failures} failures`);
    process.exit(1);
}
console.log("ok: parse, compose, problem and choices hold, with 5000 random edits");
