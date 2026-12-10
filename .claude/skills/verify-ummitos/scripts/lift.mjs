// lift.mjs: takes plain JS functions out of a QML file so node can run them. With a revision, reads that commit's file.
// Node accepts more than Qt's JS engine (flatMap, object spread), so a pass here does not prove the shell can run the code.
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));

export function source(file, rev) {
    return rev ? execFileSync("git", ["-C", repo, "show", `${rev}:${file}`], { encoding: "utf8" }) : readFileSync(repo + file, "utf8");
}

// The QML functions are plain JS once their type annotations are stripped.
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

// Returns the last named function; the others are its helpers, stubs are the QML names they read,
// and state holds the properties they write.
export function lift(file, names, { stubs = {}, state = {}, rev } = {}) {
    const src = source(file, rev);
    const body = names.map(n => cut(src, file, n)).join("\n");
    return new Function("state", ...Object.keys(stubs), `with (state) {\n${body}\nreturn ${names.at(-1)};\n}`)(state, ...Object.values(stubs));
}
