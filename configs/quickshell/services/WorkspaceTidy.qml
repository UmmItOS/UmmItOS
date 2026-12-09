pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import ".."

// The bar's tidy button: the workspaces on this monitor with windows become 1, 2, 3 … in the order they had, and you land on the one you were on.
Singleton {
    id: root

    property bool busy: false
    readonly property int activeId: Hyprland.focusedWorkspace?.id ?? 0
    // What the button would do now, from what Hyprland reports.
    readonly property var preview: {
        const known = [...Hyprland.workspaces.values].filter(w => w && w.id > 0);
        const home = {};
        for (const w of known)
            home[w.id] = w.monitor?.name ?? "";
        const windows = [...Hyprland.toplevels.values].filter(t => t && (t.workspace?.id ?? 0) > 0).map(t => ({
                    address: root.whole(t.address),
                    ws: t.workspace.id,
                    monitor: home[t.workspace.id] ?? ""
                }));
        const spaces = known.map(w => ({
                    id: w.id,
                    monitor: home[w.id],
                    windows: windows.filter(x => x.ws === w.id).length
                }));
        return root.plan(spaces, windows, {
            ws: root.activeId,
            monitor: Hyprland.focusedMonitor?.name ?? "",
            window: root.whole(Hyprland.activeToplevel?.address)
        });
    }
    readonly property bool needed: root.preview.needed && !root.busy

    // Workspaces with windows take the lowest numbers no other monitor holds, in order: [{id, monitor, windows}], [{address, ws, monitor}], {ws, monitor, window}.
    function plan(workspaces: var, windows: var, active: var): var {
        const mine = workspaces.filter(w => w.monitor === active.monitor && w.id > 0);
        const taken = new Set(workspaces.filter(w => w.monitor !== active.monitor && w.id > 0).map(w => w.id));
        const used = mine.filter(w => w.windows > 0).map(w => w.id).sort((a, b) => a - b);
        // Each target is at most its source, so going up never lands on a workspace not yet emptied.
        const target = {};
        let n = 0;
        for (const id of used) {
            do
                n++;
            while (taken.has(n));
            target[id] = n;
        }
        const moves = [];
        for (const id of used) {
            if (target[id] === id)
                continue;
            for (const w of windows) {
                if (w.ws === id && w.monitor === active.monitor)
                    moves.push({
                        address: w.address,
                        to: target[id]
                    });
            }
        }
        let focus = 0;
        if (target[active.ws] !== undefined) {
            focus = target[active.ws];
        } else if (used.length) {
            // On an empty one: the nearest with windows, the lower first.
            const near = used.reduce((a, b) => Math.abs(b - active.ws) < Math.abs(a - active.ws) ? b : a);
            focus = target[near];
        }
        return {
            moves: moves,
            focus: focus,
            needed: moves.length > 0 || (focus !== 0 && focus !== active.ws)
        };
    }

    // Quickshell may give the address without 0x; Hyprland wants it with.
    function whole(address: var): string {
        const a = String(address ?? "");
        return a === "" || a.startsWith("0x") ? a : "0x" + a;
    }

    // Lua for Hyprland; an address or a number that is not plain cancels all of it, so the focus never moves alone.
    function lua(p: var, active: int): string {
        const ok = n => Number.isInteger(n) && n > 0 && n < 1000;
        if (!p.moves.every(m => /^0x[0-9a-f]{1,16}$/i.test(m.address) && ok(m.to)))
            return "";
        const lines = p.moves.map(m => `hl.dispatch(hl.dsp.window.move({ workspace = ${m.to}, follow = false, window = "address:${m.address}" }))`);
        if (ok(p.focus) && p.focus !== active)
            lines.push(`hl.dispatch(hl.dsp.focus({ workspace = ${p.focus} }))`);
        return lines.join("\n");
    }

    function tidy(): void {
        if (!root.needed)
            return;
        const code = root.lua(root.preview, root.activeId);
        if (code === "")
            return;
        root.busy = true;
        runner.command = ["hyprctl", "eval", code];
        runner.running = true;
    }

    Process {
        id: runner

        onExited: root.busy = false
    }
}
