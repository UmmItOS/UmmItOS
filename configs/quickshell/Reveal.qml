import QtQuick

NumberAnimation {
    property bool opening

    duration: opening ? Theme.duration.expressiveDefaultSpatial : Theme.duration.expressiveFastSpatial
    easing.type: Easing.BezierSpline
    easing.bezierCurve: opening ? Theme.curve.expressiveDefaultSpatial : Theme.curve.emphasizedAccel
}
