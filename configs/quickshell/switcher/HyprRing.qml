import QtQuick
import ".."

// A shader, not a Shape: the cards resize every frame and a Shape rebuilt its path each time.
ShaderEffect {
    property var colours: Theme.hyprBorder.active
    property real radius: 0
    readonly property real thickness: Theme.hyprBorder.width
    readonly property size size: Qt.size(width, height)
    readonly property vector4d stops: Qt.vector4d(Theme.hyprBorder.stops[0], Theme.hyprBorder.stops[1], Theme.hyprBorder.stops[2], Theme.hyprBorder.stops[3])
    readonly property color c0: colours[0]
    readonly property color c1: colours[1]
    readonly property color c2: colours[2]
    readonly property color c3: colours[3]

    fragmentShader: Qt.resolvedUrl("ring.frag.qsb")
}
