#!/usr/bin/env node
// check-doctor-docker.mjs: the health check's Docker part, on a stub docker, so no container is needed or touched.
// Usage: node check-doctor-docker.mjs   (exit 0 = holds)
import { spawnSync } from "node:child_process";
import { chmodSync, mkdtempSync, mkdirSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
let failures = 0;
const eq = (what, want, got) => JSON.stringify(want) === JSON.stringify(got) || (failures++ < 10 && console.log(`FAIL ${what}\n     want ${JSON.stringify(want)}\n     got  ${JSON.stringify(got)}`));

// containers: [[name, interval as docker prints it, or "" for none]]; null = no docker; "down" = docker without a daemon.
function lines(containers) {
    const home = mkdtempSync(tmpdir() + "/doc-dk-"), bin = home + "/bin";
    mkdirSync(bin);
    mkdirSync(home + "/.config/quickshell", { recursive: true });
    symlinkSync(repo + "configs/quickshell", home + "/.config/quickshell/ummitos");
    if (containers !== null) {
        const rows = containers === "down" ? "" : containers.map(([n, i]) => `/${n}\t${i}`).join("\n");
        writeFileSync(bin + "/docker", `#!/bin/sh
case "$1" in
	ps) ${containers === "down" ? "exit 1" : containers.map((_, i) => `echo id${i}`).join("; ") || "true"} ;;
	inspect) printf '%s\\n' '${rows.replace(/\t/g, "\t")}' ;;
esac
`);
        chmodSync(bin + "/docker", 0o755);
    }
    // With no docker asked for, a real one on this machine is hidden behind an empty file.
    const hide = containers === null ? ["--dev-bind", "/", "/", "--ro-bind", "/dev/null", "/usr/bin/docker"] : [];
    const r = spawnSync(hide.length ? "bwrap" : "bash", hide.length ? [...hide, "bash", repo + "script/misc/doctor.sh"] : [repo + "script/misc/doctor.sh"], { env: { PATH: bin + ":" + process.env.PATH.split(":").filter(p => !/docker/.test(p)).join(":"), HOME: home, XDG_CONFIG_HOME: home + "/.config", XDG_STATE_HOME: home + "/state" }, encoding: "utf8", timeout: 90000 });
    rmSync(home, { recursive: true, force: true });
    return (r.stdout ?? "").split("\n").filter(l => l.split("\t")[1] === "Docker");
}
const kind = l => l.split("\t")[0], title = l => l.split("\t")[2];

const none = lines(null);
eq("no docker: nothing said", [], none);
eq("a daemon that is down: nothing said", [], lines("down"));
eq("nothing running: nothing said", [], lines([]));

const fast = lines([["api-1", "5s"], ["db-1", "30s"], ["old-1", "1m0s"], ["plain-1", ""], ["slow-1", "1h0m0s"], ["zero-1", "0s"]]);
eq("only the frequent one is a warning", ["warn\tDocker\tapi-1"], fast.filter(l => kind(l) === "warn").map(l => l.split("\t").slice(0, 3).join("\t")));
eq("the warning gives the interval and a way out", true, /5 ?s/.test(fast.find(l => kind(l) === "warn")?.split("\t")[3] ?? "") && /30 ?s/.test(fast.find(l => kind(l) === "warn")?.split("\t")[3] ?? "") && /docker stop api-1/.test(fast.find(l => kind(l) === "warn")?.split("\t")[3] ?? ""));
eq("the default of 30 s (0s) is not frequent", 1, fast.filter(l => kind(l) === "warn").length);
eq("every minute or hourly is fine", [], fast.filter(l => /old-1|slow-1|plain-1|zero-1|db-1/.test(title(l)) && kind(l) !== "ok"));
const calm = lines([["a-1", "30s"], ["b-1", ""]]);
eq("all calm: one ok line", ["ok"], calm.map(kind));
const edge = lines([["x-1", "29s"], ["y-1", "10s"], ["z-1", "1m30s"], ["w-1", "500ms"]]);
eq("29 s and 10 s and 500 ms warn, 90 s does not", ["x-1", "y-1", "w-1"], edge.filter(l => kind(l) === "warn").map(title));

if (failures) {
    console.log(`${failures} failures`);
    process.exit(1);
}
console.log("ok: frequent Docker health checks are warned about, calm ones and a missing docker are not");
