pragma Singleton

import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick
import ".."

Singleton {
    id: root

    readonly property string file: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/ummitos/wifi.json"
    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property string current: root.wifi?.networks.values.find(n => n.connected)?.name ?? ""

    property var data: ({
            networks: {},
            now: ""
        })
    property bool loaded: false
    property bool primed: false
    property var saved: []

    function record(): void {
        if (!loaded || !primed || root.wifi === null || data.now === current)
            return;
        const networks = data.networks;
        if (current !== "")
            networks[current] = {
                count: (networks[current]?.count ?? 0) + 1,
                since: Date.now()
            };
        data = {
            networks: networks,
            now: current
        };
        store.setText(JSON.stringify(data));
    }

    function forget(): void {
        data = {
            networks: {},
            now: current
        };
    }

    function refresh(): void {
        list.running = true;
    }

    onCurrentChanged: record()

    Timer {
        onTriggered: {
            root.primed = true;
            root.record();
        }

        running: true
        interval: Theme.duration.osdArm
    }

    FileView {
        id: store

        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                if (parsed && parsed.networks)
                    root.data = parsed;
            } catch (e) {}
            root.loaded = true;
            root.record();
        }
        onLoadFailed: {
            root.loaded = true;
            root.record();
        }

        path: root.file
        printErrors: false
    }

    Process {
        id: list

        command: ["nmcli", "-t", "-f", "NAME,TYPE,TIMESTAMP", "connection", "show"]

        stdout: StdioCollector {
            onStreamFinished: {
                const rows = [];
                for (const line of text.split("\n")) {
                    const m = line.match(/^((?:\\.|[^:])*):([^:]*):(\d+)$/);
                    if (m && m[2] === "802-11-wireless")
                        rows.push({
                            name: m[1].replace(/\\(.)/g, "$1"),
                            lastUsed: Number(m[3])
                        });
                }
                root.saved = rows;
            }
        }
    }
}
