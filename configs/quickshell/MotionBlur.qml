import QtQuick
import QtQuick.Effects

MultiEffect {
    required property real settled

    blurEnabled: true
    blurMax: Theme.motionBlur
    blur: 1 - Math.max(0, Math.min(1, settled))
}
