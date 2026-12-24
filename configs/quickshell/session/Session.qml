pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property bool open: false

    readonly property var actions: [
        {
            id: "lock",
            icon: "lock",
            label: "Lock",
            key: "l",
            command: null
        },
        {
            id: "suspend",
            icon: "bedtime",
            label: "Suspend",
            key: "s",
            command: ["systemctl", "suspend"]
        },
        {
            id: "hibernate",
            icon: "dark_mode",
            label: "Hibernate",
            key: "h",
            command: ["systemctl", "hibernate"]
        },
        {
            id: "logout",
            icon: "logout",
            label: "Log out",
            key: "e",
            command: ["hyprctl", "dispatch", "exit", "1"]
        },
        {
            id: "soft-reboot",
            icon: "autorenew",
            label: "Soft reboot",
            key: "f",
            command: ["systemctl", "soft-reboot"]
        },
        {
            id: "reboot",
            icon: "restart_alt",
            label: "Reboot",
            key: "r",
            command: ["systemctl", "reboot"]
        },
        {
            id: "shutdown",
            icon: "power_settings_new",
            label: "Shut down",
            key: "p",
            command: ["systemctl", "poweroff"]
        }
    ]

    function run(index: int): void {
        const action = actions[index];
        if (!action || !open)
            return;
        open = false;
        if (action.command)
            Quickshell.execDetached(["sh", "-c", `
                title=$1 upgrading=$2; shift 2
                why=$("$@" 2>&1) && exit
                systemctl is-active --quiet ummitos-upgrade && why=$upgrading
                notify-send -a Session -u critical -- "$title" "$why"`, "sh", I18n.t("%1 did not work").arg(I18n.t(action.label)), I18n.t("The system is upgrading. Try again when it has finished.")].concat(action.command));
        else
            lockLater.restart();
    }

    function indexForKey(key: string): int {
        return actions.findIndex(a => a.key === key.toLowerCase());
    }

    Timer {
        id: lockLater

        onTriggered: Lock.lock()

        interval: Theme.duration.expressiveFastSpatial
    }

    IpcHandler {
        function toggle(): void {
            root.open = !root.open;
        }

        function close(): void {
            root.open = false;
        }

        target: "session"
    }
}
