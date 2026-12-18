import QtQuick

Text {
    id: root

    property real fill: 0
    property int grade: Theme.icon.grade
    property int size: Theme.icon.normal

    font.family: "Material Symbols Rounded"
    font.pixelSize: root.size

    font.variableAxes: ({
            FILL: root.fill.toFixed(1),
            GRAD: root.grade,
            opsz: root.size,
            wght: Theme.weight.regular
        })

    Behavior on fill {
        NumberAnimation {
            duration: Theme.duration.expressiveFastEffects
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curve.standard
        }
    }
}
