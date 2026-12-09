#!/usr/bin/env node
// check-hypr-rules.mjs: Settings.rulesCurrent(), which tells whether a user's windowrules.lua can read the "One window per workspace" switch.
// Run on the repo's file and on the handler that older installs have, so the check is not just its own idea of a file.
// Usage: node check-hypr-rules.mjs   (exit 0 = holds)
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { lift } from "./lift.mjs";

const repo = fileURLToPath(new URL("../../../../", import.meta.url));
const rulesCurrent = lift("configs/quickshell/settings/Settings.qml", ["rulesCurrent"]);
const path = "configs/hypr/hyprland/windowrules.lua";

let failures = 0;
function eq(what, want, got) {
    if (want !== got && failures++ < 8) console.log(`FAIL ${what}\n     want ${want}\n     got  ${got}`);
}

const current = readFileSync(repo + path, "utf8");
// The handler every install had before the switch: it never looks at desktop.conf.
const before = `hl.window_rule({ name = "zoom-float", match = { class = "^(zoom)$" }, float = true })

hl.on("window.open", function(w)
    if not w or w.floating or not w.workspace or w.workspace.special then
        return
    end
    local tiled = 0
    for _, win in ipairs(hl.get_workspace_windows(w.workspace.id)) do
        if not win.floating then
            tiled = tiled + 1
        end
    end
    if tiled > 2 then
        hl.dispatch(hl.dsp.window.move({ workspace = "empty", follow = true }))
    end
end)
`;
eq("the repo's file", true, rulesCurrent(current));
eq("the handler from before the switch", false, rulesCurrent(before));
eq("no file", false, rulesCurrent(""));
eq("an old file that only mentions it in a comment", false, rulesCurrent(before + "\n-- perworkspace\n"));
eq("the setting name alone, without the file it lives in", false, rulesCurrent('local x = "perworkspace=1"'));
eq("the repo's file with the reading line removed", false, rulesCurrent(current.replace(/perworkspace=1/g, "")));
eq("CRLF line ends", true, rulesCurrent(current.replace(/\n/g, "\r\n")));

if (failures) {
    console.log(`${failures} failures`);
    process.exit(1);
}
console.log("ok: rulesCurrent tells the new rule file from the old one");
