pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property int count: 0

    function update(): void {
        Quickshell.execDetached(["kitty", "--execute", Quickshell.env("HOME") + "/script/misc/update.sh"]);
    }

    function check(): void {
        if (!scan.running)
            scan.running = true;
        if (!notices.running)
            notices.running = true;
    }

    Timer {
        onTriggered: root.check()

        running: true
        repeat: true
        triggeredOnStart: false
        interval: Theme.duration.updatesCheck
    }

    Timer {
        onTriggered: root.check()

        running: true
        interval: Theme.duration.updatesFirst
    }

    Process {
        id: notices

        command: ["bash", Quickshell.env("HOME") + "/script/misc/advisories.sh", "--notify"]
    }

    FileView {
        onFileChanged: root.check()

        path: Quickshell.env("HOME") + "/script/misc/update.log"
        watchChanges: true
        printErrors: false
    }

    Process {
        id: scan

        command: ["sh", "-c", `
            command -v checkupdates >/dev/null || exit 0
            out=$(checkupdates 2>/dev/null)
            [ $? -eq 1 ] && exit 1
            n=$(printf '%s\\n' "$out" | sed '/^$/d' | wc -l)
            command -v paru >/dev/null && n=$((n + $(paru -Qua 2>/dev/null | wc -l)))
            echo $n`]

        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(text);
                if (!isNaN(n))
                    root.count = n;
            }
        }
    }
}
