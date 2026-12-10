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
    // Pinned: the Alt release no longer closes it.
    property bool pinned: false
    property bool overviewing: false

    // Entries go null while workspaces are created and destroyed.
    readonly property var workspaces: [...Hyprland.workspaces.values].filter(w => w && w.id > 0).sort((a, b) => a.id - b.id)

    // The selection follows its workspace when others come and go.
    property int selectedId: -1
    // Hyprland.focusedWorkspace lags a commit by a beat, so Alt+Tab starts from what we last knew.
    property int currentId: -1

    readonly property string shotPath: Quickshell.env("XDG_RUNTIME_DIR") + "/ummitos-overview/screen.ppm"
    property bool shotReady: false
    property int shotCount: 0
    readonly property string shotUrl: "file://" + shotPath + "?" + shotCount
    // The workspace the overview opened on: the picture only matches it.
    property int startId: -1
    readonly property int startIndex: workspaces.findIndex(w => w.id === startId)
    // Captures and decode happen here, off the zoom's first frames.
    property bool warming: false
    // The hot corner fired; the window ripples the corner.
    signal cornerHit

    // What a key does. The selection moves while Alt is held; once Alt is up, any other key lets go, so it never stays open.
    function act(key: int, modifiers: int, pinned: bool, columns: int): var {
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
        if (key === Qt.Key_Backtab || key === Qt.Key_Left)
            return op("", -1);
        if (key === Qt.Key_Right)
            return op("", 1);
        if (key === Qt.Key_Down)
            return op("", columns);
        if (key === Qt.Key_Up)
            return op("", -columns);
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
            // Alt+Tab stays open until Enter, a click or Escape, so a missed Alt release cannot strand it.
            pinned = true;
            const here = workspaces.findIndex(w => w.id === currentId);
            index = here < 0 ? 0 : here;
        }
        index = (index + delta + count) % count;
    }

    // The compositor's release bind would otherwise ignore the pin.
    function release(): void {
        if (pinned)
            return;
        commit();
    }

    // The overview flag outlives its close by the exit.
    function cycle(delta: int): void {
        // Alt+Tab right after the hot corner is Alt+Tab, not a pinned overview.
        warming = false;
        warmLimit.stop();
        if (!open)
            overviewing = false;
        step(delta);
    }

    function commit(): void {
        if (!open)
            return;
        open = false;
        pinned = false;
        const target = workspaces[index];
        if (target && target.id !== currentId) {
            currentId = target.id;
            target.activate();
        }
    }

    function cancel(): void {
        open = false;
        pinned = false;
    }

    function overview(fromCorner: bool): void {
        if (fromCorner)
            cornerHit();
        if (open)
            return cancel();
        if (grab.running || warming)
            return;
        warming = true;
        // Full-resolution picture for the zoom to start from (~25ms, PPM).
        shotReady = false;
        grab.command = ["sh", "-c", 'mkdir -p -m 700 "$(dirname "$1")" && grim -t ppm -o "$2" "$1"', "sh", shotPath, Hyprland.focusedMonitor?.name ?? ""];
        grab.running = true;
    }

    function reveal(): void {
        if (!warming)
            return;
        warming = false;
        overviewing = true;
        step(0);
        startId = selectedId;
        pinned = true;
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
        index = i >= 0 ? i : Math.max(0, Math.min(index, workspaces.length - 1));
        selectedId = workspaces[index]?.id ?? -1;
    }

    onOpenChanged: {
        // Cleared after the exit has had time to play.
        if (!open)
            overviewDone.restart();
        else
            overviewDone.stop();
    }

    Timer {
        id: warmLimit

        onTriggered: root.reveal()

        interval: Theme.duration.warmLimit
    }

    Process {
        id: grab

        onExited: code => {
            root.shotCount++;
            root.shotReady = code === 0;
            if (!root.shotReady)
                return root.reveal();
            warmLimit.restart();
        }
    }

    Timer {
        id: overviewDone

        // The picture is let go too, not kept decoded until the next overview.
        onTriggered: {
            root.overviewing = false;
            root.shotReady = false;
        }

        interval: Theme.duration.expressiveDefaultSpatial
    }

    GlobalShortcut {
        onPressed: root.cycle(1)

        appid: "quickshell"
        name: "switcherNext"
        description: "Cycle workspaces forward"
    }

    // Hyprland's bind layer eats the Alt release; its release bind wins.
    GlobalShortcut {
        // A real release bind arrives as released; an IPC dispatch arrives as pressed.
        onPressed: root.release()
        onReleased: root.release()

        appid: "quickshell"
        name: "switcherCommit"
        description: "Commit the workspace switch"
    }

    GlobalShortcut {
        onPressed: root.cycle(-1)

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

        function overview(): void {
            root.overview(false);
        }

        target: "switcher"
    }
}
