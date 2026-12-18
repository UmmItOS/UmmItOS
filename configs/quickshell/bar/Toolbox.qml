pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    property bool open: false
    property bool ready: false

    function toggle(): void {
        open = !open;
        saved.setText(open ? "1\n" : "0\n");
    }

    FileView {
        id: saved

        onLoaded: {
            root.open = text().trim() === "1";
            Qt.callLater(() => root.ready = true);
        }

        onLoadFailed: Qt.callLater(() => root.ready = true)

        path: Quickshell.statePath("toolbox.txt")
        printErrors: false
        blockWrites: false
    }
}
