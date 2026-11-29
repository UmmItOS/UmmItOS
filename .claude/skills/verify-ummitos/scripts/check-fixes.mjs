#!/usr/bin/env node
// check-fixes.mjs: properties that past fixes restored, on generated input. Each must hold now and fail on the code
// just before its fix, so every property is shown to catch its bug.
// Usage: node check-fixes.mjs   (exit 0 = all hold now and all fail on the old code)
import { lift } from "./lift.mjs";

let seed;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
const pick = list => list[below(list.length)];
const text = (parts, most) => Array.from({ length: below(most + 1) }, () => pick(parts)).join("");
const times = (n, make) => Array.from({ length: n }, make);
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);
const I18n = { t: s => s };
const describe = rev => lift("configs/quickshell/scan/Scan.qml", ["decode", "pairs", "describe"], { stubs: { I18n }, rev });

// Each check returns the first input that breaks the property, or undefined.
const checks = [
    ["696965d", "a Wi-Fi code says No password exactly when it has none", rev => {
        const run = describe(rev);
        const types = [undefined, "", "nopass", "NOPASS", "NoPass", "WPA", "WEP", "SAE", "nopass2"];
        return types.map(t => `WIFI:${t === undefined ? "" : `T:${t};`}S:net;P:x;;`).find((code, i) => {
            const open = !types[i] || types[i].toLowerCase() === "nopass";
            return run(code).fields.find(f => f[0] === "Security")[1] !== (open ? "No password" : types[i]);
        });
    }],
    ["38fb4b9", "only well-formed tel: and geo: codes get a handler", rev => {
        const run = describe(rev);
        const good = [["tel:+852(1234)-5678", "tel"], ["TEL:999", "tel"], ["geo:22.3,-114.2", "geo"], ["geo:22.3,114.2,5?z=3", "geo"]];
        const wrong = good.find(([code, kind]) => run(code).kind !== kind);
        if (wrong) return wrong;
        const parts = ["1", "22.3", ",", "-", "+", "(", "?", "=", ";", "/", "'", "$", "`", "&", "a", "%20"];
        return times(20000, () => pick(["tel:", "geo:"]) + text(parts, 8)).find(code => {
            const kind = run(code).kind;
            const rest = code.slice(4);
            if (kind === "tel") return [...rest].some(c => !"0123456789+().-".includes(c));
            if (kind === "geo") return /[^\w.=,;&+%?-]/.test(rest) || rest.split(/[?;]/)[0].split(",").length < 2;
            return kind !== "text";
        });
    }],
    ["a434818", "the accent field takes only real colours", rev => {
        const Qt = { rgba: (...c) => c };
        const run = lift("configs/quickshell/bar/AccentPicker.qml", ["parse"], { stubs: { Qt }, rev });
        const channel = ["0", "7", "255", "256", "999"], alpha = [undefined, "", "0", ".5", "0.25", "1", "1.0", "1.5", "2", "x"];
        return times(5000, () => [pick(channel), pick(channel), pick(channel), pick(alpha)]).find(([r, g, b, a]) => {
            const ok = [r, g, b].every(v => Number(v) <= 255) && (a === undefined || a !== "" && Number(a) >= 0 && Number(a) <= 1);
            const want = ok ? [r / 255, g / 255, b / 255, Number(a ?? 1)] : null;
            return !same(run(`rgba(${[r, g, b].join(", ")}${a === undefined ? "" : `, ${a}`})`), want);
        }) ?? ["#12345", "#1234567", "#gggggg", "red", ""].find(s => run(s) !== null)
            ?? ["#a1B2c3", "#80a1B2c3"].find(s => run(s) !== s);
    }],
    ["4794ccb", "only a real agent question opens the Bluetooth dialog", rev => {
        const ask = (chunk, devices = []) => {
            const state = { kind: "", passkey: "", name: "", open: false };
            const Bluez = { Bluetooth: { devices: { values: devices } }, BluetoothDeviceState: { Connecting: 1 } };
            lift("configs/quickshell/bar/BtAsk.qml", ["heard"], { stubs: { Bluez, I18n }, state, rev })(chunk);
            return state;
        };
        const real = {
            "Request confirmation\n[agent] Confirm passkey 123456": ["pair", "123456"],
            "Request authorization\n[agent] Accept pairing": ["pair", ""],
            "Authorize service\n[agent] Authorize service 0000110b-0000": ["service", ""],
        };
        const missed = Object.entries(real).find(([chunk, [kind, key]]) => {
            const s = ask(chunk);
            return !s.open || s.kind !== kind || s.passkey !== key;
        });
        if (missed) return missed;
        const phone = { name: "Phone", pairing: true }, other = { name: "Other", pairing: true }, near = { name: "Near", pairing: false, state: 1 };
        const named = [[[phone, near], true], [[phone, other], false], [[near], false], [[], false]]
            .find(([devices, known]) => (ask(Object.keys(real)[0], devices).name === "Phone") !== known || !known && devices.some(d => d.name === ask(Object.keys(real)[0], devices).name));
        if (named) return named;
        const lines = ["Request confirmation", "Request authorization", "Authorize service", "[agent] Confirm passkey 123456",
            "[agent] Confirm passkey 12345", "[agent] Accept pairing", "Device [agent] Confirm passkey 999999", "[agent] Accept pairing now", "[CHG] Device"];
        const asks = ["[agent] Confirm passkey 123456", "[agent] Accept pairing"];
        return times(5000, () => times(1 + below(4), () => pick(lines))).find(l =>
            ask(l.join("\n")).open !== (lines.slice(0, 3).includes(l.at(-2)) && asks.includes(l.at(-1))));
    }],
    ["33170f8", "the switcher starts from the focused workspace and wraps", rev => {
        for (let count = 1; count <= 6; count++)
            for (let here = 0; here < count; here++)
                for (const delta of [1, -1]) {
                    // The flag can be off on the workspace in use, so nothing here sets it.
                    const workspaces = times(count, (_, i) => ({ id: i, focused: false }));
                    const state = { workspaces, open: false, index: 0 };
                    lift("configs/quickshell/switcher/Switcher.qml", ["step"], { stubs: { Hyprland: { focusedWorkspace: workspaces[here] } }, state, rev })(delta);
                    if (!state.open || state.index !== (here + delta + count) % count) return { count, here, delta, got: state.index };
                }
    }],
    ["a5d9f27", "the OSD shows volume up to its limit and all else up to 100%", rev => {
        return times(5000, () => ({ kind: pick(["volume", "brightness", "mic"]), limit: pick([1, 1.25, 1.5]), v: below(400) / 100 - 1 })).find(({ kind, limit, v }) => {
            const state = { primed: true, icon: "", label: "", kind: "", value: 0, muted: false, shown: false };
            lift("configs/quickshell/osd/Osd.qml", ["present"], { stubs: { Audio: { limit }, hide: { restart() {} } }, state, rev })(kind, v, false);
            const top = kind === "volume" ? limit : 1;
            return state.value !== (v < 0 ? 0 : v > top ? top : v);
        });
    }],
];

let failed = 0;
for (const [fix, name, check] of checks) {
    const run = rev => {
        seed = 1;
        return check(rev);
    };
    let now, before;
    try {
        now = run();
        before = run(`${fix}^`);
    } catch (e) {
        // A crash is no proof that the property caught the bug.
        now = `error: ${e.message}`;
    }
    const ok = now === undefined && before !== undefined;
    if (!ok) failed++;
    console.log(`${ok ? "ok  " : "FAIL"} ${fix} ${name}${now !== undefined ? `; breaks now on ${JSON.stringify(now)}` : ok ? `; old code breaks on ${JSON.stringify(before)}` : "; the old code passes too"}`);
}
process.exit(failed ? 1 : 0);
