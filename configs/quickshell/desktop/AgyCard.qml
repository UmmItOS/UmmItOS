pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: card

    readonly property bool wanted: Settings.agyShow && AgyUsage.detected
    readonly property string note: !AgyUsage.available ? I18n.t("You don't have Antigravity.") : AgyUsage.failed ? I18n.t("Antigravity usage could not be read. Is it signed in?") : ""
    readonly property string dated: AgyUsage.stamp > 0 ? I18n.t("Numbers from %1").arg(Qt.formatDateTime(new Date(AgyUsage.stamp), "ddd d MMM HH:mm")) : ""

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
                source: Qt.resolvedUrl("antigravity.png")
                sourceSize: Qt.size(Theme.icon.small * 2, Theme.icon.small * 2)
                fillMode: Image.PreserveAspectFit
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: I18n.t("Antigravity usage")
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
                font.weight: Theme.weight.medium
            }
        }

        Repeater {
            model: AgyUsage.groups.length

            delegate: ColumnLayout {
                id: group

                required property int index
                readonly property var entry: AgyUsage.groups[group.index] ?? null

                Layout.fillWidth: true
                spacing: Theme.spacing.extraSmall

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: group.entry?.name ?? ""
                    elide: Text.ElideRight
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.smaller
                    font.weight: Theme.weight.bold
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacing.large
                    uniformCellSizes: true

                    UsageMeter {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        title: I18n.t("5 hours")
                        now: AgyUsage.now / 1000
                        entry: AgyUsage.view(group.entry?.five ?? null, AgyUsage.now / 1000)
                    }

                    UsageMeter {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        title: I18n.t("This week")
                        now: AgyUsage.now / 1000
                        entry: AgyUsage.view(group.entry?.week ?? null, AgyUsage.now / 1000)
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: text !== ""
            textFormat: Text.PlainText
            text: [card.note, card.dated].filter(line => line !== "").join("\n")
            wrapMode: Text.WordWrap
            color: AgyUsage.failed ? Theme.warn : Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.smaller
        }
    }
}
