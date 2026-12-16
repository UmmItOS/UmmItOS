pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: card

    readonly property bool wanted: Settings.claudeShow && card.face !== "wait"
    readonly property var usage: ClaudeUsage.usage
    readonly property real latest: Math.max(card.usage.five?.at ?? 0, card.usage.week?.at ?? 0)
    readonly property string face: ClaudeUsage.face(ClaudeUsage.detected, ClaudeUsage.available, ClaudeUsage.noneAt(ClaudeUsage.rows, ClaudeUsage.now / 1000), ClaudeUsage.problem, card.latest)
    readonly property bool absent: card.face === "absent"
    readonly property bool bare: card.absent || card.face === "other"
    readonly property string note: card.absent ? I18n.t("You don't have Claude Code.") : card.face === "other" ? I18n.t("This login has no usage limits to show.") : card.face === "problem" ? I18n.t(ClaudeUsage.problem) : card.face === "empty" ? I18n.t("Numbers appear after Claude Code's next reply.") : ""

    implicitWidth: Theme.widgetWidth
    implicitHeight: body.implicitHeight + Theme.spacing.large * 2
    radius: Theme.rounding.extraLarge
    color: Theme.scrim(Theme.panelTint)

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

            Image {
                Layout.preferredWidth: Theme.icon.small
                Layout.preferredHeight: Theme.icon.small
                source: Qt.resolvedUrl("claudecode.svg")
                sourceSize: Qt.size(Theme.icon.small * 2, Theme.icon.small * 2)
                fillMode: Image.PreserveAspectFit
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

        }

        UsageMeter {
            Layout.fillWidth: true
            now: ClaudeUsage.now / 1000
            title: I18n.t("5 hours")
            entry: card.bare ? null : card.usage.five
        }

        UsageMeter {
            Layout.fillWidth: true
            now: ClaudeUsage.now / 1000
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
