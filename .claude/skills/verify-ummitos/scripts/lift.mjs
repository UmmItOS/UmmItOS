import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));

export function source(file, rev) {
    return rev ? execFileSync("git", ["-C", repo, "show", `${rev}:${file}`], { encoding: "utf8" }) : readFileSync(repo + file, "utf8");
}

function cut(src, file, name) {
    const start = src.indexOf(`    function ${name}(`);
    if (start < 0) throw new Error(`${file} has no function ${name}`);
    let depth = 0;
    for (let i = src.indexOf("{", start); i < src.length; i++) {
        if (src[i] === "{") depth++;
        else if (src[i] === "}" && --depth === 0)
            return src.slice(start, i + 1).replace(/\(([^)]*)\)\s*:\s*[A-Za-z<>]+\s*\{/, (_, args) => `(${args.replace(/:\s*[A-Za-z]+/g, "")}) {`).trim();
    }
    throw new Error(`unbalanced braces in ${name}`);
}

export function lift(file, names, { stubs = {}, state = {}, rev } = {}) {
    const src = source(file, rev);
    const body = names.map(n => cut(src, file, n)).join("\n");
    return new Function("state", ...Object.keys(stubs), `with (state) {\n${body}\nreturn ${names.at(-1)};\n}`)(state, ...Object.values(stubs));
}
