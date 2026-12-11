import Quickshell
import Quickshell.Wayland
import QtQuick
import ".."

PanelWindow {
    id: root

    required property var modelData

    screen: modelData
    WlrLayershell.namespace: "sao-edge"
    WlrLayershell.layer: WlrLayer.Top
    exclusionMode: ExclusionMode.Ignore

    anchors {
        top: true
        left: true
    }

    margins.top: Theme.barHeight
    implicitWidth: Theme.sao.edge
    implicitHeight: Math.round((modelData?.height ?? 0) * Theme.sao.edgeReach)
    color: "transparent"

    Rectangle {
        anchors.fill: parent
        color: Theme.sao.orange
        opacity: pull.pressed || pull.containsMouse ? 1 : 0

        Behavior on opacity {
            FastFade {}
        }
    }

    MouseArea {
        id: pull

        property real from: 0
        property bool pulled: false

        onPressed: mouse => {
            from = mouse.y;
            pulled = false;
        }

        onPositionChanged: mouse => {
            if (pressed && !pulled && mouse.y - from > Theme.sao.pull) {
                pulled = true;
                Sao.show(root.modelData);
            }
        }

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    }
}
