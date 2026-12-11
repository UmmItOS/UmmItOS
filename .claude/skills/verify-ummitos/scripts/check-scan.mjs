#!/usr/bin/env node
import { lift } from "./lift.mjs";

const describe = lift("configs/quickshell/scan/Scan.qml", ["decode", "pairs", "describe"]);

const links = [
    "https://bank.example/login",
    "https://user:pw@bank.example/x",
    "https://evil.example\\@bank.example/login",
    "https:///evil.example",
    "https://\\evil.example/x",
    "https:///bank.example@evil.example",
    "https://\\/evil.example",
    "https://BANK.Example/x",
    "https://bank%2Eexample/",
    "https://bank.example:8443/x",
    "https://a+b.example/",
];

let failed = 0;
for (const link of links) {
    const shown = describe(link);
    const host = (shown.fields ?? []).find(f => f[0] === "Host")?.[1] ?? "";
    const browser = new URL(link).hostname;
    const ok = host === browser && shown.title === browser;
    if (!ok) failed++;
    console.log(`${ok ? "ok  " : "FAIL"} ${JSON.stringify(link)} panel=${JSON.stringify(host)} title=${JSON.stringify(shown.title)} browser=${JSON.stringify(browser)}`);
}
console.log(failed ? `${failed} of ${links.length} links are labelled with a host the browser would not open` : `all ${links.length} links agree`);
process.exit(failed ? 1 : 0);
