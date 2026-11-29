#!/usr/bin/env node
// check-notice-links.mjs: for any notification body, Notifs.safeBody() leaves live only b, i, u, br and web links
// that show their own address and have no user part as a browser (WHATWG) parses them.
// Usage: node check-notice-links.mjs [revision]   (exit 0 = holds; a revision tests that commit's code)
import { lift, source } from "./lift.mjs";

const rev = process.argv[2];
const bodyChars = Number(/int bodyChars: (\d+)/.exec(source("configs/quickshell/Theme.qml"))[1]);
const safeBody = lift("configs/quickshell/notifications/Notifs.qml", ["safeBody"], { stubs: { Theme: { notification: { bodyChars } } }, rev });

function problem(body) {
    const rest = safeBody(body).replace(/<a href="([^"]*)">([^<]*)<\/a>/g, (all, href, text) => {
        if (href !== text || !/^https?:\/\//i.test(href)) return all;
        try {
            const url = new URL(href);
            return url.username || url.password ? all : "";
        } catch {
            return ""; // No browser opens it.
        }
    }).replace(/<\/?[biu]>|<br\s*\/?>/gi, "");
    return rest.includes("<") ? rest.slice(rest.indexOf("<"), rest.indexOf("<") + 120) : "";
}

// Seeded, so a failure repeats.
let seed = 1;
const below = n => (seed = (seed * 48271) % 2147483647) % n;
const pick = list => list[below(list.length)];
const parts = ["/", "\\", "@", ":", "?", "#", "%40", "bank.example", "evil.example", "a", "&amp;", "\t", "<", ">", '"'];
const join = (list, n) => Array.from({ length: below(n) }, () => pick(list)).join("");
const link = () => `<a href="${pick(["https://", "http://", "HTTPS://", "https:", "file://", "javascript:"])}${join(parts, 8)}">${pick(["Your bank", "<b>x</b>", "<img src=x>", ""])}</a>`;
const piece = () => pick([link, link, () => pick(["<b>", "</b>", "<br/>", "<b onclick=x>", "<img src='http://x/'>", "<a href='https://x'>", "</a>", "<", "text"])])();

const bodies = [
    '<a href="https:///bank.example@evil.example/">Your bank</a>',
    '<a href="https://\\/bank.example@evil.example/">Your bank</a>',
    '<a href="https://bank.example@evil.example/">Your bank</a>',
    '<a href="https://evil.example/">Your bank</a>',
    '<img src="http://evil.example/x.png">',
];
for (let i = 0; i < 50000; i++) {
    const pad = below(20) ? "" : "x".repeat(bodyChars - below(60));
    bodies.push(pad + Array.from({ length: 1 + below(4) }, piece).join(""));
}

const failed = bodies.map(body => [body, problem(body)]).filter(([, why]) => why);
for (const [body, why] of failed.slice(0, 5))
    console.log(`FAIL ${JSON.stringify(body.slice(-160))}\n     left live: ${JSON.stringify(why)}`);

// A safe link must stay live, or escaping everything would pass.
const good = '<a href="https://bank.example/@user?x=1">https://bank.example/@user?x=1</a>';
const kept = safeBody(good) === good;
if (!kept) console.log("FAIL a plain web link did not stay live");
console.log(failed.length ? `${failed.length} of ${bodies.length} bodies leave something unsafe live` : `all ${bodies.length} bodies are safe`);
process.exit(failed.length || !kept ? 1 : 0);
