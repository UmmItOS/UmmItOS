pragma Singleton

import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool open: false
    property int tab: 0

    function toggle(): void {
        open = !open;
    }

    function toggleTab(index: int): void {
        if (open && tab === index) {
            open = false;
            return;
        }
        tab = index;
        open = true;
    }

    IpcHandler {
        function toggle(): void {
            root.toggle();
        }

        function tab(index: int): void {
            root.tab = index;
            root.open = true;
        }

        function close(): void {
            root.open = false;
        }

        function toggleTab(index: int): void {
            root.toggleTab(index);
        }

        target: "dashboard"
    }
}
