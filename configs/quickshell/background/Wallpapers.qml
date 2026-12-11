pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.wallpaper"
    readonly property string statePath: Quickshell.statePath("wallpaper.txt")

    property list<string> list: []
    property bool pickerOpen
    property bool browserOpen

    property string actual
    property string previewPath
    readonly property string current: previewPath !== "" ? previewPath : actual

    property bool reveal: false

    property bool pendingRandom: false

    property string folder: ""
    readonly property var inFolder: folder === "" ? [] : list.filter(p => p.startsWith(dir + "/" + folder + "/"))
    readonly property var pool: inFolder.length > 0 ? inFolder : list

    readonly property var folders: {
        const counts = {};
        for (const p of list) {
            const parts = p.slice(dir.length + 1).split("/").slice(0, -1);
            for (let i = 1; i <= parts.length; i++) {
                const key = parts.slice(0, i).join("/");
                counts[key] = (counts[key] ?? 0) + 1;
            }
        }
        return Object.keys(counts).map(k => k.split("/")).sort((a, b) => {
            for (let i = 0; i < Math.min(a.length, b.length); i++)
                if (a[i] !== b[i])
                    return a[i].localeCompare(b[i]);
            return a.length - b.length;
        }).map(parts => {
            const path = parts.join("/");
            return {
                path: path,
                name: parts[parts.length - 1],
                depth: parts.length - 1,
                count: counts[path]
            };
        });
    }

    readonly property bool filtered: inFolder.length > 0
    readonly property bool scanning: scan.running
    property bool ready: false
    property int loading: 2

    function name(path: string): string {
        const base = path.slice(path.lastIndexOf("/") + 1);
        const dot = base.lastIndexOf(".");
        return dot > 0 ? base.slice(0, dot) : base;
    }

    function loadedOne(): void {
        if (--loading === 0)
            scan.running = true;
    }

    function setFolder(path: string): void {
        folder = path;
        folderFile.setText(path);
        setRandom();
    }

    function setRandom(): void {
        pendingRandom = true;
        scan.running = true;
    }

    function pickRandom(): void {
        const from = pool;
        if (from.length === 0)
            return;
        reveal = true;
        let next = from[Math.floor(Math.random() * from.length)];
        if (from.length > 1)
            while (next === actual)
                next = from[Math.floor(Math.random() * from.length)];
        set(next);
        Qt.callLater(() => reveal = false);
    }

    function preview(path: string): void {
        previewPath = path;
    }

    function clearPreview(): void {
        previewPath = "";
    }

    function set(path: string): void {
        actual = path;
        previewPath = "";
        stateFile.setText(path);
    }

    onPickerOpenChanged: {
        if (pickerOpen) {
            browserOpen = false;
            scan.running = true;
        }
    }

    onBrowserOpenChanged: {
        if (browserOpen) {
            pickerOpen = false;
            scan.running = true;
        }
    }

    Process {
        id: scan

        command: ["find", root.dir, "-type", "f", "-regex", ".*\\.\\(jpg\\|png\\|jpeg\\)"]

        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.trim().split("\n").filter(l => l !== "");
                if (found.join("\n") !== root.list.join("\n"))
                    root.list = found;
                if (root.pendingRandom || !root.actual || !root.list.includes(root.actual)) {
                    root.pendingRandom = false;
                    root.pickRandom();
                }
                root.ready = true;
            }
        }
    }

    FileView {
        id: stateFile

        onLoaded: {
            const saved = text().trim();
            if (saved)
                root.actual = saved;
            root.loadedOne();
        }

        onLoadFailed: root.loadedOne()

        path: root.statePath
        printErrors: false
        blockWrites: false
    }

    FileView {
        id: folderFile

        onLoaded: {
            root.folder = text().trim();
            root.loadedOne();
        }

        onLoadFailed: root.loadedOne()

        path: Quickshell.statePath("wallpaper-folder.txt")
        printErrors: false
        blockWrites: false
    }

    IpcHandler {
        function next(): void {
            root.setRandom();
        }

        function set(path: string): void {
            if (root.list.includes(path))
                root.set(path);
        }

        function get(): string {
            return root.actual;
        }

        function toggle(): void {
            root.pickerOpen = !root.pickerOpen;
        }

        function browse(): void {
            root.browserOpen = !root.browserOpen;
        }

        target: "wallpaper"
    }
}
