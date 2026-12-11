pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property bool open: false
    property var screen: null
    property int selected: 0
    property string card: ""
    property bool asking: false
    property int choice: 1
    property var skills: []
    property bool scanning: false
    property bool scanFailed: false

    readonly property var items: [
        {
            id: "profile",
            icon: "person",
            label: "Profile"
        },
        {
            id: "party",
            icon: "group",
            label: "Party"
        },
        {
            id: "items",
            icon: "inventory_2",
            label: "Items"
        },
        {
            id: "message",
            icon: "mail",
            label: "Message"
        },
        {
            id: "skills",
            icon: "auto_awesome",
            label: "Skills"
        },
        {
            id: "option",
            icon: "settings",
            label: "Option"
        },
        {
            id: "logout",
            icon: "logout",
            label: "Logout"
        }
    ]

    property string pendingCard: ""

    property string next: ""

    function show(on: var): void {
        if (!open)
            screen = on ?? Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0];
        open = true;
    }

    function toggle(): void {
        if (open)
            open = false;
        else
            show(null);
    }

    function select(index: int): void {
        if (index === selected)
            return;
        selected = index;
        Sounds.play("sao-tap");
    }

    function pick(index: int): void {
        if (index < 0 || index >= items.length)
            return;
        asking = false;
        selected = index;
        Sounds.play("sao-tap");
        const id = items[index].id;
        if (id === "profile" || id === "skills") {
            if (id === "skills" && skills.length === 0 && !scanning) {
                scanFailed = false;
                scan.running = true;
            }
            if (card === id) {
                card = "";
            } else if (card !== "") {
                pendingCard = id;
                card = "";
                swap.restart();
            } else {
                card = id;
            }
        } else if (id === "logout") {
            card = "";
            choice = 1;
            asking = true;
        } else {
            leave(id);
        }
    }

    function answer(): void {
        if (choice === 0)
            logout();
        else
            asking = false;
    }

    function leave(id: string): void {
        next = id;
        open = false;
        after.restart();
    }

    function logout(): void {
        asking = false;
        open = false;
        Quickshell.execDetached(Session.actions.find(a => a.id === "logout").command);
    }

    function copySkill(name: string): void {
        Quickshell.execDetached(["wl-copy", "--", "/" + name]);
    }

    onOpenChanged: {
        card = "";
        pendingCard = "";
        asking = false;
        if (open) {
            after.stop();
            next = "";
            selected = 0;
            Sounds.play("sao-open");
        }
    }

    Timer {
        id: swap

        onTriggered: if (root.open && root.pendingCard !== "") {
            root.card = root.pendingCard;
            root.pendingCard = "";
        }

        interval: Theme.duration.expressiveFastSpatial
    }

    Timer {
        id: after

        onTriggered: {
            if (root.next === "party")
                Switcher.overview(false);
            else if (root.next === "items")
                Launcher.show("apps");
            else if (root.next === "message")
                Notifs.panelOpen = true;
            else if (root.next === "option")
                Settings.open = true;
            root.next = "";
        }

        interval: Theme.duration.expressiveFastSpatial + Theme.duration.small
    }

    Process {
        id: scan

        onRunningChanged: root.scanning = running
        onExited: code => root.scanFailed = code !== 0 && root.skills.length === 0

        command: ["sh", Quickshell.shellDir + "/sao/skills.sh"]

        stdout: StdioCollector {
            onStreamFinished: root.skills = text.split("\n").filter(l => l !== "").map(l => {
                const tab = l.indexOf("\t");
                return {
                    name: tab < 0 ? l : l.slice(0, tab),
                    about: tab < 0 ? "" : l.slice(tab + 1)
                };
            })
        }
    }

    IpcHandler {
        function toggle(): void {
            root.toggle();
        }

        function close(): void {
            root.open = false;
        }

        target: "sao"
    }
}
