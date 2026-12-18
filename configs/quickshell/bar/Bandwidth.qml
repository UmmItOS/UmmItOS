pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

RowLayout {
    id: root

    readonly property real busyAt: Theme.bar.busyAt

    spacing: 0

    component Rate: RowLayout {
        required property string glyph
        required property real value

        spacing: Theme.spacing.extraSmall

        MaterialIcon {
            Layout.alignment: Qt.AlignVCenter
            text: parent.glyph
            color: parent.value > root.busyAt ? Theme.accentText : Theme.dim
            size: Theme.icon.small

            Behavior on color {
                ColorAnimation {
                    duration: Theme.duration.expressiveDefaultEffects
                }
            }
        }

        Text {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: Theme.control.readout
            horizontalAlignment: Text.AlignLeft
            text: Net.human(parent.value)
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.smaller

            font.features: ({
                    tnum: 1
                })
        }
    }

    Rate {
        Layout.alignment: Qt.AlignVCenter
        glyph: "south"
        value: Net.downRate
    }

    Rate {
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: Theme.spacing.small
        glyph: "north"
        value: Net.upRate
    }

    TapHandler {
        onTapped: Dashboard.toggleTab(1)
    }

    HoverHandler {
        id: hover
    }

    Tip {
        anchorItem: root
        body: BandwidthChart {}
        wanted: hover.hovered
    }
}
