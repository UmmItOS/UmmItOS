pragma ComponentBehavior: Bound

import QtQuick

// One choice of a list that drops down under the field. The row holding it needs `z` while it is open.
Item {
    id: root

    required property var values
    required property string current
    property bool open: false
    property int marked: 0
    property string label

    signal picked(string value)

    function toggle(): void {
        root.marked = Math.max(0, root.values.indexOf(root.current));
        root.open = !root.open;
        if (root.open)
            root.forceActiveFocus();
    }

    function pick(value: string): void {
        root.open = false;
        root.picked(value);
    }

    Keys.onPressed: event => {
        const step = event.key === Qt.Key_Down ? 1 : event.key === Qt.Key_Up ? -1 : 0;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)
            root.open ? root.pick(root.values[root.marked]) : root.toggle();
        else if (root.open && step !== 0)
            root.marked = (root.marked + step + root.values.length) % root.values.length;
        else if (root.open && event.key === Qt.Key_Escape)
            root.open = false;
        else
            return;
        event.accepted = true;
    }
    onActiveFocusChanged: {
        if (!activeFocus)
            root.open = false;
    }
    onVisibleChanged: root.open = false

    implicitHeight: Theme.control.field
    activeFocusOnTab: true
    Accessible.role: Accessible.ComboBox
    Accessible.name: root.label

    // Under the field and list, reaching across the window: a press there closes the list and goes on to what is below.
    MouseArea {
        x: -Theme.fallbackScreen.width
        y: -Theme.fallbackScreen.height
        width: Theme.fallbackScreen.width * 2
        height: Theme.fallbackScreen.height * 2
        enabled: root.open
        onPressed: mouse => {
            const at = mapToItem(root, mouse.x, mouse.y);
            if (!root.contains(at))
                root.open = false;
            mouse.accepted = false;
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.rounding.full
        color: Theme.bgTray

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.glass
            visible: fieldHover.hovered || root.activeFocus
        }

        Text {
            anchors {
                left: parent.left
                right: chevron.left
                leftMargin: Theme.spacing.large
                verticalCenter: parent.verticalCenter
            }

            textFormat: Text.PlainText
            text: root.current
            elide: Text.ElideRight
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.smaller
        }

        MaterialIcon {
            id: chevron

            anchors {
                right: parent.right
                rightMargin: Theme.spacing.medium
                verticalCenter: parent.verticalCenter
            }

            text: "expand_more"
            color: Theme.dim
            size: Theme.icon.small
            rotation: root.open ? 180 : 0

            Behavior on rotation {
                NumberAnimation {
                    duration: Theme.duration.expressiveFastSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.emphasized
                }
            }
        }

        HoverHandler {
            id: fieldHover

            cursorShape: Qt.PointingHandCursor
        }

        TapHandler {
            onTapped: root.toggle()
        }
    }

    Rectangle {
        id: list

        y: root.height + Theme.spacing.extraSmall
        width: root.width
        height: rows.implicitHeight + Theme.spacing.extraSmall * 2
        radius: Theme.rounding.large
        color: Theme.bgTray
        visible: opacity > 0
        opacity: root.open ? 1 : 0
        scale: root.open ? 1 : Theme.popScale
        transformOrigin: Item.Top
        layer.enabled: opacity < 1

        layer.effect: MotionBlur {
            settled: list.opacity
        }

        Behavior on opacity {
            FastFade {}
        }

        Behavior on scale {
            NumberAnimation {
                duration: Theme.duration.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curve.emphasizedDecel
            }
        }

        // The list is see-through glass; this keeps the rows under it from showing.
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.scrim(1)
        }

        Column {
            id: rows

            anchors {
                fill: parent
                margins: Theme.spacing.extraSmall
            }

            Repeater {
                model: root.values

                Rectangle {
                    id: row

                    required property string modelData
                    required property int index

                    width: rows.width
                    height: Theme.control.field
                    radius: Theme.rounding.full
                    color: row.modelData === root.current ? Theme.accent : root.marked === row.index ? Theme.glass : "transparent"

                    Behavior on color {
                        FastColor {}
                    }

                    Text {
                        anchors {
                            left: parent.left
                            right: parent.right
                            margins: Theme.spacing.medium
                            verticalCenter: parent.verticalCenter
                        }

                        textFormat: Text.PlainText
                        text: row.modelData
                        elide: Text.ElideRight
                        color: row.modelData === root.current ? Theme.accentOn : Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize.smaller
                    }

                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                        onHoveredChanged: {
                            if (hovered)
                                root.marked = row.index;
                        }
                    }

                    // Takes the press, so nothing under the list gets it.
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.pick(row.modelData)
                    }
                }
            }
        }
    }
}
