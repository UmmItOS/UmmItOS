pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: meter

    property var entry: null
    property string title: ""
    property real now: 0
    readonly property color ink: (meter.entry?.pct ?? 0) >= Theme.usage.high ? Theme.urgent : (meter.entry?.pct ?? 0) >= Theme.usage.warn ? Theme.warn : Theme.accentText

    visible: opacity > 0
    opacity: meter.entry !== null ? 1 : 0
    spacing: Theme.spacing.extraSmall

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.duration.expressiveDefaultEffects
        }
    }

    RowLayout {
        Layout.fillWidth: true

        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: meter.title
            elide: Text.ElideRight
            color: Theme.fg
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
            font.weight: Theme.weight.medium
        }

        Text {
            textFormat: Text.PlainText
            text: Math.floor(meter.entry?.pct ?? 0) + "%"
            color: Theme.fg
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.fontSize.larger
            font.weight: Theme.weight.bold

            font.features: ({
                    tnum: 1
                })
        }
    }

    Rectangle {
        id: track

        Layout.fillWidth: true
        implicitHeight: Theme.usage.bar
        radius: height / 2
        color: Theme.glass

        Rectangle {
            width: track.width * (meter.entry?.pct ?? 0) / 100
            height: track.height
            radius: track.radius
            color: meter.ink

            Behavior on width {
                NumberAnimation {
                    duration: Theme.duration.expressiveDefaultSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.emphasizedDecel
                }
            }

            Behavior on color {
                FastColor {}
            }
        }
    }

    Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        visible: text !== ""
        text: !meter.entry ? "" : meter.entry.reset ? I18n.t("Reset since last seen (estimate)") : meter.entry.resets > 0 ? I18n.t("Resets in %1").arg(Countdown.format(meter.entry.resets - meter.now)) : ""
        elide: Text.ElideRight
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize.smaller
    }
}
