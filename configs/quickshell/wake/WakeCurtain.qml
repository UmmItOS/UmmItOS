pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import ".."

Item {
    id: root

    property real dark: 0
    property string picture: ""

    readonly property real reach: Math.hypot(width, height) / 2

    function radius(progress: real): real {
        return -Theme.wakeSoft + progress * (reach + Theme.wakeSoft);
    }

    visible: dark > 0

    component Glow: MultiEffect {
        anchors.fill: pill
        source: pill
        autoPaddingEnabled: true
        blurEnabled: true
        visible: Wake.draw > 0 && Wake.open < 0.5

        transform: Scale {
            origin.x: root.width / 2
            xScale: Wake.draw
        }
    }

    Item {
        id: blurred

        anchors.fill: parent

        Image {
            id: before

            anchors.fill: parent
            source: root.picture
            asynchronous: true
            cache: false
            visible: false
        }

        MultiEffect {
            anchors.fill: parent
            source: before
            visible: before.status === Image.Ready
            blurEnabled: true
            blurMax: Theme.wakeBlur
            blur: 1
        }
    }

    ShaderEffectSource {
        id: hazeShot

        anchors.fill: parent
        sourceItem: blurred
        hideSource: true
        visible: false
    }

    ShaderEffect {
        property var source: hazeShot
        property size size: Qt.size(width, height)
        property real reveal: root.radius(Wake.open)
        property real soft: Theme.wakeSoft
        property real haze: Wake.haze
        property real dim: Theme.wakeDim
        property real hasPicture: before.status === Image.Ready ? 1 : 0

        anchors.fill: parent

        fragmentShader: Qt.resolvedUrl("curtain.frag.qsb")
    }

    Rectangle {
        id: pill

        anchors.centerIn: parent
        width: parent.width
        height: Theme.spacing.small
        radius: height / 2
        color: Theme.accent2
        visible: false
        layer.enabled: true
    }

    Glow {
        blurMax: Theme.wakeGlow
        blur: 1
        brightness: Theme.wake.haloBrightness
        opacity: 1 - Wake.open * 2
    }

    Glow {
        blurMax: Theme.spacing.large
        blur: Theme.wake.coreBlur
        opacity: (1 - Wake.open * 2) * Theme.wake.coreOpacity
    }
}
