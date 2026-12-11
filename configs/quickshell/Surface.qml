import QtQuick

Rectangle {
    id: root

    property color tone: Theme.bgAlt
    property real lift: Theme.lift.card

    gradient: Gradient {
        GradientStop {
            position: 0
            color: Qt.lighter(root.tone, root.lift)
        }

        GradientStop {
            position: Theme.lift.reach
            color: root.tone
        }
    }
}
