import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import ".."

Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property var modelData

        readonly property bool seen: (Hyprland.monitorFor(modelData)?.activeWorkspace?.toplevels.values.length ?? 0) === 0
        readonly property bool shared: win.seen && Notifs.toastScreen === (modelData?.name ?? "")
        readonly property real down: win.shared && Notifs.toastHeight > 0 ? Notifs.toastHeight + Theme.spacing.medium : 0
        readonly property real cardLeft: (modelData?.width ?? Theme.fallbackScreen.width) - Theme.windowInset - Theme.widgetWidth
        readonly property real left: {
            const f = win.seen && Notifs.flyout && Notifs.flyoutScreen === (modelData?.name ?? "") && Notifs.flyoutRight > win.cardLeft;
            const fromFlyout = f ? win.cardLeft + Theme.widgetWidth - Notifs.flyoutLeft + Theme.spacing.small : 0;
            return Math.max(fromFlyout, win.shared && Notifs.panelOpen ? Theme.notification.width : 0);
        }
        // not childrenRect: it counts hidden cards, left at x 0, and the mask would take the whole desktop's clicks
        readonly property var cards: [weather, media, deepseek, countdown, claude, agy].filter(c => c.visible)
        readonly property real cardsX: Math.min(stack.width, ...win.cards.map(c => c.x))
        readonly property real cardsHeight: Math.max(0, ...win.cards.map(c => c.y + c.height))

        screen: modelData
        visible: weather.opacity > 0 || media.opacity > 0 || deepseek.opacity > 0 || countdown.opacity > 0 || claude.opacity > 0 || agy.opacity > 0
        WlrLayershell.namespace: "ummitos-widgets"
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore

        anchors {
            top: true
            right: true
        }

        margins {
            top: Theme.barHeight + Theme.windowInset
            right: Theme.windowInset
        }

        implicitWidth: (modelData?.width ?? Theme.fallbackScreen.width) - Theme.windowInset * 2
        implicitHeight: (modelData?.height ?? Theme.fallbackScreen.height) - Theme.barHeight - Theme.windowInset * 2
        color: "transparent"

        mask: Region {
            x: stack.x + win.cardsX + shift.x
            y: stack.y + shift.y
            width: stack.width - win.cardsX
            height: win.cardsHeight
        }

        // a second column starts to the left when the cards do not fit the height
        Flow {
            id: stack

            anchors.fill: parent
            flow: Flow.TopToBottom
            layoutDirection: Qt.RightToLeft
            spacing: Theme.spacing.medium

            transform: Translate {
                id: shift

                x: -Math.min(win.left, win.cardsX)
                y: Math.min(win.down, win.height - win.cardsHeight)

                Behavior on x {
                    NumberAnimation {
                        duration: Theme.duration.expressiveDefaultSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curve.emphasizedDecel
                    }
                }

                Behavior on y {
                    NumberAnimation {
                        duration: Theme.duration.expressiveDefaultSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curve.emphasizedDecel
                    }
                }
            }

            move: Transition {
                NumberAnimation {
                    properties: "x,y"
                    duration: Theme.duration.expressiveDefaultSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.emphasizedDecel
                }
            }

            WeatherCard {
                id: weather
            }

            MediaCard {
                id: media
            }

            DeepSeekCard {
                id: deepseek
            }

            CountdownCard {
                id: countdown
            }

            ClaudeCard {
                id: claude
            }

            AgyCard {
                id: agy
            }
        }
    }
}
