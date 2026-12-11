pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property bool open: false
    property var outputs: []
    property string primary: ""
    property var snapshot: null
    property var restoring: null
    property int remaining: 0
    property string queued: ""
    property bool stale: false

    readonly property string undoFile: Quickshell.env("XDG_RUNTIME_DIR") + "/ummitos-displays-revert-" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + ".lua"
    readonly property int seconds: Math.round(Theme.duration.displayConfirm / Theme.duration.second)
    readonly property bool confirming: root.snapshot !== null
    readonly property string secondary: (root.outputs.find(o => o.name !== root.primary && !o.disabled) ?? root.outputs.find(o => o.name !== root.primary))?.name ?? ""
    readonly property string mode: {
        if (root.outputs.some(o => o.mirrorOf !== "none"))
            return "mirror";
        const on = root.outputs.filter(o => !o.disabled);
        if (on.length === 1)
            return on[0].name === root.primary ? "single" : "second";
        return "extend";
    }

    function refresh(): void {
        if (reader.running)
            root.stale = true;
        else
            reader.running = true;
    }

    function run(lua: string): void {
        if (runner.running) {
            root.queued = lua;
            return;
        }
        runner.command = ["hyprctl", "eval", lua];
        runner.running = true;
    }

    function rule(e: var): string {
        const head = `output = "${e.name}", disabled = ${e.off}, mirror = "${e.mirror}"`;
        return "hl.monitor({ " + head + (e.off ? "" : `, mode = "${e.mode}", position = "${e.position}", scale = ${e.scale}`) + " })";
    }

    function script(entries: var): string {
        return entries.filter(e => !e.off && e.mirror === "").concat(entries.filter(e => !e.off && e.mirror !== ""), entries.filter(e => e.off)).map(root.rule).join("\n");
    }

    function keepOf(o: var): var {
        return o.disabled ? {
            mode: "preferred",
            scale: o.scale > 0 ? o.scale : 1
        } : {
            mode: o.width + "x" + o.height + "@" + o.refreshRate.toFixed(2),
            scale: o.scale
        };
    }

    function planFor(mode: string): var {
        const plan = root.outputs.map(o => {
            const first = o.name === root.primary;
            const keep = root.keepOf(o);
            return {
                name: o.name,
                off: mode === "single" ? !first : mode === "second" ? o.name !== root.secondary : false,
                mirror: mode === "mirror" && !first ? root.primary : "",
                mode: keep.mode,
                position: mode === "extend" && !first ? "auto-right" : "auto",
                scale: keep.scale
            };
        });
        if (plan.length > 0 && plan.every(e => e.off))
            (plan.find(e => e.name === root.primary) ?? plan[0]).off = false;
        return plan;
    }

    function restorePlan(was: var): var {
        const here = root.outputs.map(o => o.name);
        const plan = was.filter(o => here.includes(o.name)).map(o => {
            const keep = root.keepOf(o);
            return {
                name: o.name,
                off: o.disabled,
                mirror: here.includes(o.mirrorOf) ? o.mirrorOf : "",
                mode: keep.mode,
                position: o.x + "x" + o.y,
                scale: keep.scale
            };
        });
        if (plan.length === 0 && root.outputs.length > 0) {
            const keep = root.keepOf(root.outputs[0]);
            plan.push({
                name: root.outputs[0].name,
                off: false,
                mirror: "",
                mode: keep.mode,
                position: "auto",
                scale: keep.scale
            });
        }
        if (plan.length > 0 && plan.every(e => e.off)) {
            plan[0].off = false;
            plan[0].position = "auto";
        }
        for (const e of plan) {
            if (!plan.some(t => t.name === e.mirror && t.off === false))
                e.mirror = "";
        }
        return plan;
    }

    function rescue(delay: int, age: int): void {
        Quickshell.execDetached(["sh", "-c", 'sleep "$1"; f="$2"; [ -f "$f" ] && [ $(( $(date +%s) - $(stat -c %Y "$f") )) -ge "$3" ] && hyprctl eval "$(cat "$f")" && rm -f "$f"', "sh", String(delay), root.undoFile, String(age)]);
    }

    function sweep(): void {
        Quickshell.execDetached(["sh", "-c", 'for f in "$XDG_RUNTIME_DIR"/ummitos-displays-revert*.lua; do [ "$f" = "$1" ] || rm -f "$f"; done', "sh", root.undoFile]);
    }

    function forget(): void {
        Quickshell.execDetached(["rm", "-f", root.undoFile]);
    }

    function apply(mode: string): void {
        if (root.outputs.length < 2 || mode === root.mode || runner.running || reader.running || root.queued !== "")
            return;
        if (!root.confirming)
            root.snapshot = root.outputs;
        root.remaining = root.seconds;
        undo.setText(root.script(root.restorePlan(root.snapshot)) + "\n-- " + Date.now());
        root.rescue(root.seconds, root.seconds);
        root.run(root.script(root.planFor(mode)));
    }

    function keep(): void {
        root.snapshot = null;
        root.forget();
        root.open = false;
    }

    function revert(): void {
        const was = root.snapshot;
        if (!was)
            return;
        root.snapshot = null;
        const plan = root.restorePlan(was);
        if (plan.length > 0) {
            root.restoring = was;
            root.run(root.script(plan));
        } else {
            root.forget();
        }
    }

    Component.onCompleted: {
        root.refresh();
        root.sweep();
        root.rescue(0, 0);
    }

    onOpenChanged: {
        if (root.open && !root.confirming && Hyprland.focusedMonitor?.name)
            root.primary = Hyprland.focusedMonitor.name;
        if (root.open)
            root.refresh();
        else
            root.revert();
    }

    Timer {
        onTriggered: {
            if (--root.remaining <= 0)
                root.revert();
        }

        running: root.confirming
        interval: Theme.duration.second
        repeat: true
    }

    Connections {
        function onRawEvent(event: var): void {
            if (event.name === "monitoradded" || event.name === "monitorremoved")
                root.refresh();
        }

        target: Hyprland
    }

    Process {
        id: runner

        onExited: code => {
            root.refresh();
            if (root.queued !== "") {
                const next = root.queued;
                root.queued = "";
                root.run(next);
                return;
            }
            const was = root.restoring;
            root.restoring = null;
            if (was && code !== 0) {
                root.snapshot = was;
                root.remaining = root.seconds;
                root.rescue(root.seconds, root.seconds);
            } else if (!root.confirming) {
                root.forget();
            }
        }
    }

    Process {
        id: reader

        onExited: {
            if (root.stale) {
                root.stale = false;
                root.refresh();
            }
        }

        command: ["hyprctl", "-j", "monitors", "all"]

        stdout: StdioCollector {
            onStreamFinished: {
                let all;
                try {
                    all = JSON.parse(text);
                } catch (e) {
                    return;
                }
                const list = all.filter(m => /^[A-Za-z0-9_-]+$/.test(m.name));
                const names = {};
                for (const m of list)
                    names[m.id] = m.name;
                const before = root.outputs.map(o => o.name).sort().join();
                root.outputs = list.map(m => ({
                            name: m.name,
                            description: m.description ?? "",
                            width: m.width,
                            height: m.height,
                            refreshRate: m.refreshRate,
                            x: m.x,
                            y: m.y,
                            scale: m.scale,
                            disabled: m.disabled,
                            mirrorOf: m.mirrorOf === "none" ? "none" : (names[m.mirrorOf] ?? String(m.mirrorOf)),
                            focused: m.focused
                        }));
                if (!list.some(m => m.name === root.primary))
                    root.primary = (list.find(m => !m.disabled) ?? list[0])?.name ?? "";
                if (root.confirming && before !== list.map(m => m.name).sort().join())
                    root.revert();
            }
        }
    }

    FileView {
        id: undo

        path: root.undoFile
        printErrors: false
        blockWrites: true
    }

    IpcHandler {
        function toggle(): void {
            root.open = !root.open;
        }

        function close(): void {
            root.open = false;
        }

        target: "displays"
    }
}
