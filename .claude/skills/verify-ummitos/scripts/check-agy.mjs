#!/usr/bin/env node
import assert from "node:assert/strict";
import { lift } from "./lift.mjs";

const file = "configs/quickshell/services/AgyUsage.qml";
const parse = lift(file, ["parse"]);
const view = lift(file, ["view"]);
const answer = buckets => JSON.stringify({ status: "SUCCESS", command: { data: { groups: [{ name: "G", buckets }] } } });

const [g] = parse(answer([{ window: "weekly", remaining_fraction: 0.25, reset_time: "1970-01-01T00:16:40Z" }, { window: "5h" }]));
assert.deepEqual(g.week, { pct: 75, resets: 1000 });
assert.deepEqual(g.five, { pct: 100, resets: 0 }, "an omitted fraction is nothing left");
for (const bad of ["", "Error: Please sign in", "{}", '{"status":"ERROR"}', answer([])])
    assert.equal(parse(bad), null, bad);
assert.equal(view(g.week, 999).pct, 75);
assert.deepEqual(view(g.week, 1000), { pct: 0, resets: 1000, reset: true });
assert.equal(view(g.five, 1e12).reset, false);
assert.equal(view(null, 0), null);
console.log("check-agy: ok");
