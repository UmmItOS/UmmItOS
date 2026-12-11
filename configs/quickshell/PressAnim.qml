import QtQuick

NumberAnimation {
    duration: Theme.duration.expressiveFastEffects
    easing.type: Easing.BezierSpline
    easing.bezierCurve: Theme.curve.standard
}
