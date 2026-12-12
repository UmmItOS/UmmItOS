pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

Rectangle {
    id: card

    readonly property bool wanted: Settings.countdownShow
    property var held: Countdown.current
    readonly property int count: Countdown.upcoming.length

    implicitWidth: Theme.widgetWidth
    implicitHeight: body.implicitHeight + Theme.spacing.large * 2
    radius: Theme.rounding.extraLarge
    color: Theme.scrim(Theme.panelTint)

    visible: opacity > 0
    opacity: card.wanted && Countdown.current !== null ? 1 : 0
    layer.enabled: opacity < 1

    layer.effect: MotionBlur {
        settled: card.opacity
    }

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.duration.expressiveDefaultEffects
        }
    }

    component Arrow: Item {
        id: slot

        property int by: 1

        implicitWidth: arrow.implicitWidth
        implicitHeight: arrow.implicitHeight

        MaterialIcon {
            id: arrow

            anchors.centerIn: parent
            text: slot.by < 0 ? "chevron_left" : "chevron_right"
            color: tap.containsMouse ? Theme.accentText : Theme.fg
            size: Theme.icon.normal
            scale: tap.pressed ? Theme.pressScale : 1

            Behavior on color {
                FastColor {}
            }

            Behavior on scale {
                PressAnim {}
            }
        }

        MouseArea {
            id: tap

            onClicked: Countdown.step(slot.by)

            anchors.fill: parent
            anchors.margins: -Theme.spacing.extraSmall
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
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

        spacing: Theme.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacing.small

            MaterialIcon {
                text: "schedule"
                color: Theme.dim
                size: Theme.icon.small
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: I18n.t("Next up")
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
                font.weight: Theme.weight.medium
            }
        }

        ColumnLayout {
            id: face

            Layout.fillWidth: true
            spacing: Theme.spacing.extraSmall

            transform: Translate {
                id: slide
            }

            ParallelAnimation {
                id: swap

                NumberAnimation {
                    target: face
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Theme.duration.expressiveDefaultEffects
                }

                NumberAnimation {
                    target: slide
                    property: "x"
                    from: Theme.spacing.large
                    to: 0
                    duration: Theme.duration.expressiveDefaultSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.emphasizedDecel
                }
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: card.held?.title ?? ""
                elide: Text.ElideRight
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.normal
                font.weight: Theme.weight.medium
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: card.held ? Countdown.format(card.held.at - Countdown.now / 1000) : ""
                elide: Text.ElideRight
                color: Theme.fg
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.fontSize.extraLarge
                font.weight: Theme.weight.bold

                font.features: ({
                        tnum: 1
                    })
            }

            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: card.held ? Countdown.stamp(card.held.at) : ""
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Theme.spacing.small
                visible: (card.held?.venue ?? "") !== ""

                MaterialIcon {
                    text: "place"
                    color: Theme.dim
                    size: Theme.icon.small
                }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: card.held?.venue ?? ""
                    elide: Text.ElideRight
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.smaller
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: Theme.spacing.small
            Layout.bottomMargin: Theme.spacing.small
            visible: card.count > 1
            implicitHeight: Theme.hairline
            color: Theme.glass
        }

        RowLayout {
            Layout.fillWidth: true
            visible: card.count > 1

            Arrow {
                by: -1
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                textFormat: Text.PlainText
                text: I18n.t("Item %1 of %2").arg(Countdown.shown + 1).arg(card.count)
                elide: Text.ElideRight
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }

            Arrow {
                by: 1
            }
        }
    }

    Connections {
        target: Countdown

        function onCurrentChanged(): void {
            if (Countdown.current !== null)
                card.held = Countdown.current;
        }

        function onShownChanged(): void {
            swap.restart();
        }
    }
}
