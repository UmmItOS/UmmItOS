pragma Singleton

import Quickshell
import Quickshell.Services.Mpris
import QtQuick

Singleton {
    id: root

    property var chosen: null

    readonly property var active: {
        const all = Mpris.players.values;
        if (root.chosen && all.includes(root.chosen))
            return root.chosen;
        return all.find(p => p.isPlaying) ?? all[0] ?? null;
    }

    property bool watched: false
    property int barViewers: 0
    property int cardViewers: 0

    function timeText(seconds: real): string {
        if (!seconds || seconds < 0)
            return "0:00";
        const m = Math.floor(seconds / 60);
        const s = Math.floor(seconds % 60);
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    Timer {
        onTriggered: root.active.positionChanged()

        running: (root.watched || root.cardViewers > 0) && (root.active?.isPlaying ?? false)
        interval: 1000
        repeat: true
        triggeredOnStart: true
    }
}
