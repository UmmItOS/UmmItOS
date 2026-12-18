pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property string mode: "apps"
    property bool open: false
    property bool clipboardHistory: true
    property list<var> clipboard: []

    property string decodedPath
    property string decodingId
    property string decodedText
    property string decodedTextId
    readonly property string cacheDir: Quickshell.cachePath("clipboard")

    property var launches: ({})

    function show(newMode: string): void {
        mode = newMode;
        if (newMode === "clipboard") {
            clipboard = [];
            clearDecode();
            if (clipboardHistory)
                clipList.running = true;
        }
        open = true;
    }

    function toggle(newMode: string): void {
        if (open && mode === newMode)
            open = false;
        else
            show(newMode);
    }

    function launch(entry: var): void {
        if (!open)
            return;
        open = false;
        const next = Object.assign({}, launches);
        next[entry.id] = (next[entry.id] ?? 0) + 1;
        launches = next;
        launchesFile.setText(JSON.stringify(launches));
        entry.execute();
    }

    function decode(id: string): void {
        if (!clipboardHistory || decodingId === id)
            return;
        decodingId = id;
        decodedPath = "";
        decodeProc.running = false;
        decodeProc.forId = id;
        decodeProc.command = ["sh", "-c", 'mkdir -p "$1" && f="$1/$2.png" && { [ -s "$f" ] || { cliphist decode "$2" > "$f.part" && mv "$f.part" "$f"; }; }', "sh", cacheDir, id];
        decodeProc.running = true;
    }

    function decodeText(id: string): void {
        if (!clipboardHistory)
            return;
        clearDecode();
        textProc.running = false;
        textProc.command = ["sh", "-c", 'printf "%s\\n" "$1"; cliphist decode "$1"', "sh", id];
        textProc.running = true;
    }

    function clearDecode(): void {
        decodeProc.running = false;
        textProc.running = false;
        decodingId = "";
        decodedPath = "";
        decodedText = "";
        decodedTextId = "";
    }

    function forgetClipboard(): void {
        clipList.running = false;
        clipboard = [];
        clearDecode();
    }

    function forgetLaunches(): void {
        launches = ({});
    }

    function copy(id: string): void {
        if (!open || !clipboardHistory)
            return;
        open = false;
        copyProc.command = ["sh", "-c", 'cliphist decode "$1" | wl-copy', "sh", id];
        copyProc.running = true;
    }

    FileView {
        id: launchesFile

        onLoaded: {
            try {
                root.launches = JSON.parse(text());
            } catch (e) {
                root.launches = {};
            }
        }

        path: Quickshell.statePath("launches.json")
        printErrors: false
        blockWrites: false
    }

    Process {
        id: clipList

        command: ["cliphist", "list"]

        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.clipboardHistory) {
                    root.clipboard = [];
                    root.clearDecode();
                    return;
                }
                root.clipboard = text.split("\n").filter(l => l !== "").map(line => {
                    const tab = line.indexOf("\t");
                    const preview = line.slice(tab + 1);
                    const binary = preview.match(/^\[\[ binary data (.+?) (\w+) (\d+x\d+) \]\]$/);
                    return {
                        id: line.slice(0, tab),
                        preview: preview,
                        image: binary !== null,
                        kind: binary ? binary[2] : "text",
                        detail: binary ? binary[3] + "  ·  " + binary[1] : ""
                    };
                });
                prune.command = ["sh", "-c", 'cd "$1" 2>/dev/null || exit 0; shift; for f in *.png; do case " $* " in *" ${f%.png} "*) ;; *) rm -f -- "$f" ;; esac; done', "sh", root.cacheDir, ...root.clipboard.map(c => c.id)];
                prune.running = true;
            }
        }
    }

    Process {
        id: prune
    }

    Process {
        id: copyProc
    }

    Process {
        id: decodeProc

        property string forId

        onExited: code => {
            if (code === 0 && forId === root.decodingId)
                root.decodedPath = root.cacheDir + "/" + forId + ".png";
        }
    }

    Process {
        id: textProc

        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                root.decodedText = text.slice(nl + 1);
                root.decodedTextId = text.slice(0, nl);
            }
        }
    }

    IpcHandler {
        function apps(): void {
            root.toggle("apps");
        }

        function clipboard(): void {
            root.toggle("clipboard");
        }

        function close(): void {
            root.open = false;
        }

        target: "launcher"
    }
}
