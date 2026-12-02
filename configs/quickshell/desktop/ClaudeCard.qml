pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

// Claude Code's usage: the 5-hour and weekly windows as bars, with when each resets.
Rectangle {
    id: card

    readonly property bool wanted: Settings.claudeShow && card.face !== "wait"
    // Whether the desktop shows, so the halo does not move under a window.
    property bool seen: true
    readonly property var usage: ClaudeUsage.usage
    readonly property real latest: Math.max(card.usage.five?.at ?? 0, card.usage.week?.at ?? 0)
    readonly property string face: ClaudeUsage.face(ClaudeUsage.detected, ClaudeUsage.available, ClaudeUsage.auth, ClaudeUsage.authAt, ClaudeUsage.problem, card.latest)
    readonly property bool absent: card.face === "absent"
    // Nothing to measure: no Claude Code, no login, or a login without plan limits.
    readonly property bool bare: card.absent || card.face === "out" || card.face === "other"
    readonly property string note: card.absent ? I18n.t("You don't have Claude Code.") : card.face === "out" ? I18n.t("Claude Code is not logged in.") : card.face === "other" ? I18n.t("This login has no usage limits to show.") : card.face === "problem" ? I18n.t(ClaudeUsage.problem) : card.face === "empty" ? I18n.t("Numbers appear after Claude Code's next reply.") : ""

    implicitWidth: Theme.widgetWidth
    implicitHeight: body.implicitHeight + Theme.spacing.large * 2
    radius: Theme.rounding.extraLarge
    color: Theme.scrim(Theme.panelTint)

    // Its window maps when the card has something to say, so this runs on each appearance; once faded it leaves the column.
    visible: opacity > 0
    opacity: card.wanted ? 1 : 0
    layer.enabled: opacity < 1

    layer.effect: MotionBlur {
        settled: card.opacity
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.duration.expressiveDefaultEffects
        }
    }

    component Meter: ColumnLayout {
        id: meter

        property var entry: null
        property string title: ""
        readonly property color ink: (meter.entry?.pct ?? 0) >= Theme.claude.high ? Theme.urgent : (meter.entry?.pct ?? 0) >= Theme.claude.warn ? Theme.warn : Theme.accentText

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
            implicitHeight: Theme.claude.bar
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
            text: !meter.entry ? "" : meter.entry.reset ? I18n.t("Reset since last seen (estimate)") : I18n.t("Resets in %1").arg(Countdown.format(meter.entry.resets - ClaudeUsage.now / 1000))
            elide: Text.ElideRight
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.smaller
        }
    }

    ColumnLayout {
        id: body

        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Theme.spacing.large
        }

        spacing: Theme.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            MaterialIcon {
                text: "terminal"
                color: Theme.dim
                size: Theme.icon.small
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: I18n.t("Claude Code usage")
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
                font.weight: Theme.weight.medium
            }

            Rectangle {
                id: dot

                visible: !card.absent

                implicitWidth: Theme.claude.dot
                implicitHeight: Theme.claude.dot
                radius: width / 2
                color: ClaudeUsage.open ? Theme.good : Theme.dim

                Behavior on color {
                    FastColor {}
                }

                Rectangle {
                    id: halo

                    anchors.fill: parent
                    radius: dot.radius
                    color: dot.color
                    opacity: 0

                    ParallelAnimation {
                        running: ClaudeUsage.open && card.seen && card.visible && !Lock.locked
                        loops: Animation.Infinite
                        onStopped: halo.opacity = 0

                        NumberAnimation {
                            target: halo
                            property: "scale"
                            from: 1
                            to: Theme.claude.halo
                            duration: Theme.duration.glow
                        }

                        NumberAnimation {
                            target: halo
                            property: "opacity"
                            from: Theme.claude.haloOpacity
                            to: 0
                            duration: Theme.duration.glow
                        }
                    }
                }
            }

            Text {
                visible: !card.absent
                textFormat: Text.PlainText
                text: ClaudeUsage.open ? I18n.t("Running") : I18n.t("Not running")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }
        }

        Meter {
            Layout.fillWidth: true
            title: I18n.t("5 hours")
            entry: card.bare ? null : card.usage.five
        }

        Meter {
            Layout.fillWidth: true
            title: I18n.t("This week")
            entry: card.bare ? null : card.usage.week
        }

        Text {
            Layout.fillWidth: true
            visible: text !== ""
            textFormat: Text.PlainText
            text: card.note !== "" ? card.note : I18n.t("Numbers from %1").arg(Qt.formatDateTime(new Date(card.latest * 1000), "ddd d MMM HH:mm"))
            wrapMode: Text.WordWrap
            color: card.face === "problem" ? Theme.warn : Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.smaller
        }
    }
}
