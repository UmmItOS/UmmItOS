pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    required property bool shown
    required property string name
    property real scrim: 0
    property int focusMode: WlrKeyboardFocus.Exclusive
    property bool blurIn: true

    property real reveal: root.shown ? 1 : 0
    property point lastPointer: Qt.point(-1, -1)

    signal opened

    function pointerMoved(item: Item, x: real, y: real): bool {
        const p = item.mapToItem(null, x, y);
        const first = root.lastPointer.x < 0;
        const moved = Math.abs(p.x - root.lastPointer.x) > Theme.pointerSlop || Math.abs(p.y - root.lastPointer.y) > Theme.pointerSlop;
        root.lastPointer = p;
        return !first && moved;
    }

    onShownChanged: {
        if (root.shown) {
            root.lastPointer = Qt.point(-1, -1);
            root.opened();
        }
    }

    visible: root.reveal > 0
    contentItem.layer.enabled: root.blurIn && root.reveal < 1

    contentItem.layer.effect: MotionBlur {
        settled: root.reveal
    }

    mask: root.shown ? null : passThrough

    WlrLayershell.namespace: "ummitos-" + root.name
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.shown ? root.focusMode : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: Theme.scrim(root.scrim * Math.min(1, root.reveal))

    Behavior on reveal {
        id: revealBehavior

        Reveal {
            opening: revealBehavior.targetValue > 0
        }
    }

    Region {
        id: passThrough
    }
}
