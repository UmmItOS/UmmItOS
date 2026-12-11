pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

Singleton {
    id: root

    readonly property string node: "ummitos-sound"
    readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/ummitos/sounds"

    function play(event: string): void {
        Quickshell.execDetached(["pw-play", "-P", '{ node.name = "' + root.node + '" }', dir + "/" + event]);
    }

    Process {
        running: true
        command: ["sh", "-c", 'mkdir -p "$2" || exit; for s in "$1"/*; do e=$2/${s##*/}; [ -e "$e" ] || [ -L "$e" ] || ln -s "$s" "$e"; done', "sh", Quickshell.shellDir + "/sounds", root.dir]
    }
}
