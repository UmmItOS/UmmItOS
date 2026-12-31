pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import ".."

Singleton {
    id: root

    property bool open: false
    property int index: 0
    property bool pinned: false
    property bool pointed: false
    property bool reflow: false

    readonly property var workspaces: [...Hyprland.workspaces.values].filter(w => w && w.id > 0).sort((a, b) => a.id - b.id)

    property int selectedId: -1
    property int currentId: -1
    property int landingId: -1

    function act(key: int, modifiers: int, pinned: bool): var {
        const op = (name, by) => ({
                step: by,
                op: name
            });
        if (key === Qt.Key_Escape)
            return op("cancel", 0);
        if (key === Qt.Key_Return || key === Qt.Key_Enter)
            return op("commit", 0);
        if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Meta, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_CapsLock].includes(key))
            return op("", 0);
        if (!pinned && !(modifiers & Qt.AltModifier))
            return op("release", 0);
        if (key === Qt.Key_Tab)
            return op("", modifiers & Qt.ShiftModifier ? -1 : 1);
        if (key === Qt.Key_Backtab || key === Qt.Key_Left || key === Qt.Key_Up)
            return op("", -1);
        if (key === Qt.Key_Right || key === Qt.Key_Down)
            return op("", 1);
        if (key === Qt.Key_P || key === Qt.Key_Space)
            return op("pin", 0);
        return op("", 0);
    }

    function step(delta: int): void {
        const count = workspaces.length;
        if (count === 0)
            return;

        if (!open) {
            open = true;
            pinned = true;
            const here = workspaces.findIndex(w => w.id === currentId);
            index = here < 0 ? 0 : here;
        }
        index = (index + delta + count) % count;
        pointed = false;
    }

    function point(card: int): void {
        index = card;
        pointed = true;
    }

    // Pointing at a card slides the row, so the card under a still pointer is no longer the one it chose.
    function click(card: int): void {
        if (!pointed)
            index = card;
        commit();
    }

    function release(): void {
        if (pinned)
            return;
        commit();
    }

    function commit(): void {
        if (!open)
            return;
        open = false;
        pinned = false;
        const target = workspaces[index];
        if (target && target.id !== currentId) {
            currentId = target.id;
            landingId = target.id;
        }
    }

    // Hyprland gives the keyboard back to the old window, and its workspace, if we switch while still holding it.
    function land(): void {
        const target = workspaces.find(w => w.id === landingId);
        landingId = -1;
        target?.activate();
    }

    function cancel(): void {
        open = false;
        pinned = false;
    }

    onIndexChanged: selectedId = workspaces[index]?.id ?? -1

    Component.onCompleted: currentId = Hyprland.focusedWorkspace?.id ?? -1

    Connections {
        function onFocusedWorkspaceChanged() {
            root.currentId = Hyprland.focusedWorkspace?.id ?? root.currentId;
        }

        target: Hyprland
    }

    onWorkspacesChanged: {
        const i = workspaces.findIndex(w => w.id === selectedId);
        reflow = true;
        index = i >= 0 ? i : Math.max(0, Math.min(index, workspaces.length - 1));
        reflow = false;
        selectedId = workspaces[index]?.id ?? -1;
    }

    Timer {
        onTriggered: root.land()

        interval: Theme.duration.switcherLand
        running: root.landingId >= 0 && !root.open
    }

    GlobalShortcut {
        onPressed: root.step(1)

        appid: "quickshell"
        name: "switcherNext"
        description: "Cycle workspaces forward"
    }

    GlobalShortcut {
        onPressed: root.release()
        onReleased: root.release()

        appid: "quickshell"
        name: "switcherCommit"
        description: "Commit the workspace switch"
    }

    GlobalShortcut {
        onPressed: root.step(-1)

        appid: "quickshell"
        name: "switcherPrev"
        description: "Cycle workspaces backward"
    }

    IpcHandler {
        function commit(): void {
            root.commit();
        }

        function pin(): void {
            root.pinned = !root.pinned;
        }

        target: "switcher"
    }
}
