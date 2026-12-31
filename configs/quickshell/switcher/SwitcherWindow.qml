pragma ComponentBehavior: Bound

import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import ".."

OverlayWindow {
    id: win

    property real zoom: 0
    property bool armed: false

    // The chosen card at rest: always the middle of the row, so a row still sliding lands in the zoom.
    readonly property rect zoomCard: Qt.rect(strip.x + (strip.width - strip.cellWidth) / 2, strip.y, Math.max(1, strip.cellWidth), Math.max(1, strip.cellHeight))
    readonly property bool holdsKeyboard: scope.Window.active
    readonly property real zoomW: zoomCard.width + ((win.screen?.width ?? width) - zoomCard.width) * zoom
    readonly property real zoomScale: zoomW / zoomCard.width
    readonly property real zoomX: zoomCard.x + (-stage.x - zoomCard.x) * zoom
    readonly property real zoomY: zoomCard.y + (-stage.y - zoomCard.y) * zoom

    function shiftFor(index: real, count: int, cell: real, gap: real): real {
        return ((count - 1) / 2 - index) * (cell + gap);
    }

    function levelFor(distance: int, fall: real, floor: real): real {
        return Math.max(floor, 1 - Math.abs(distance) * fall);
    }

    function titleOf(ws: var): string {
        if (!ws)
            return "";
        const all = [...ws.toplevels.values];
        if (all.length === 0)
            return I18n.t("Empty");
        const top = all.find(w => w.activated) ?? all[0];
        return top.title === "" ? ws.name : top.title;
    }

    onOpened: {
        scope.forceActiveFocus();
        if (zoomAnim.running && visible) {
            zoomAnim.to = 0;
            zoomAnim.restart();
            return;
        }
        armed = false;
        Qt.callLater(() => armed = true);
        zoomAnim.stop();
        zoom = 0;
    }

    onHoldsKeyboardChanged: {
        if (!holdsKeyboard && !shown)
            Switcher.land();
    }

    onShownChanged: {
        if (shown)
            return;
        zoomAnim.to = 1;
        zoomAnim.restart();
    }

    shown: Switcher.open
    name: "switcher"
    scrim: Theme.shade.heavy
    // The compositor fades the whole surface: a fading alpha switches its blur on or off in one step.
    color: Theme.scrim(scrim)
    HyprlandWindow.opacity: Math.min(1, reveal)

    NumberAnimation {
        id: zoomAnim

        target: win
        property: "zoom"
        duration: Theme.duration.expressiveDefaultSpatial
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.curve.emphasizedDecel
    }

    FocusScope {
        id: scope

        Keys.onPressed: event => {
            const a = Switcher.act(event.key, event.modifiers, Switcher.pinned);
            if (a.step !== 0)
                Switcher.step(a.step);
            else if (a.op === "pin")
                Switcher.pinned = !Switcher.pinned;
            else if (a.op === "cancel")
                Switcher.cancel();
            else if (a.op === "commit")
                Switcher.commit();
            else if (a.op === "release")
                Switcher.release();
            event.accepted = a.step !== 0 || a.op !== "";
        }

        Keys.onReleased: event => {
            if (event.key === Qt.Key_Alt || event.key === Qt.Key_Meta) {
                Switcher.release();
                event.accepted = true;
            }
        }

        scale: Theme.popScale + (1 - Theme.popScale) * win.reveal

        anchors.fill: parent
        focus: true

        Column {
            id: stage

            anchors.centerIn: parent
            spacing: Theme.spacing.extraLarge

            transform: [
                Scale {
                    xScale: win.zoomScale
                    yScale: win.zoomScale
                },
                Translate {
                    x: win.zoomX - win.zoomCard.x * win.zoomScale
                    y: win.zoomY - win.zoomCard.y * win.zoomScale
                }
            ]

            Row {
                id: strip

                readonly property int count: Math.max(1, Switcher.workspaces.length)
                readonly property int roomTall: win.height - caption.implicitHeight - Theme.spacing.extraLarge * 5 - spacing
                readonly property int cellWidth: Math.min(win.width * Theme.switcher.heroWidth, roomTall / Theme.switcher.aspect)
                readonly property int cellHeight: cellWidth * Theme.switcher.aspect
                // In cards, not pixels, so a size arriving late cannot slide the row.
                property real at: Switcher.index

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.spacing.large

                transform: Translate {
                    x: win.shiftFor(strip.at, strip.count, strip.cellWidth, strip.spacing)
                }

                // Smoothed, so a second Tab keeps the row's speed instead of restarting it.
                Behavior on at {
                    enabled: win.armed && !Switcher.reflow

                    SmoothedAnimation {
                        velocity: -1
                        duration: Theme.duration.small
                    }
                }

                Repeater {
                    model: Switcher.workspaces

                    Item {
                        id: cell

                        required property HyprlandWorkspace modelData
                        required property int index

                        readonly property bool current: Switcher.index === index
                        readonly property bool far: Math.abs(index - Switcher.index) > Theme.switcher.reach

                        width: strip.cellWidth
                        height: strip.cellHeight

                        HyprRing {
                            anchors.fill: card
                            anchors.margins: -Theme.hyprBorder.width
                            radius: card.radius + Theme.hyprBorder.width
                            colours: Theme.hyprBorder.inactive
                        }

                        HyprRing {
                            anchors.fill: card
                            anchors.margins: -Theme.hyprBorder.width
                            radius: card.radius + Theme.hyprBorder.width
                            colours: Theme.hyprBorder.active
                            opacity: cell.current ? 1 : 0

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.duration.expressiveDefaultEffects
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.curve.expressiveDefaultEffects
                                }
                            }
                        }

                        Surface {
                            id: card

                            readonly property var windows: cell.modelData && !cell.far && win.visible ? [...cell.modelData.toplevels.values].slice(0, Theme.switcher.previews) : []

                            anchors.fill: parent
                            anchors.margins: cell.current ? 0 : cell.width * Theme.switcher.sideInset
                            radius: Theme.rounding.extraLarge
                            tone: Theme.bgAlt

                            Behavior on anchors.margins {
                                enabled: win.armed

                                NumberAnimation {
                                    duration: Theme.duration.expressiveFastSpatial
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.curve.expressiveDefaultSpatial
                                }
                            }

                            Rectangle {
                                z: 1
                                anchors.fill: parent
                                radius: card.radius
                                color: Theme.scrim(1)
                                opacity: (1 - win.levelFor(cell.index - Switcher.index, Theme.switcher.fall, Theme.switcher.floor)) * Theme.switcher.veil

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.duration.expressiveDefaultEffects
                                        easing.type: Easing.BezierSpline
                                        easing.bezierCurve: Theme.curve.expressiveDefaultEffects
                                    }
                                }
                            }

                            ClippingRectangle {
                                anchors.fill: parent
                                anchors.margins: Theme.spacing.small
                                radius: card.radius - Theme.spacing.small
                                color: Theme.scrim(Theme.shade.stage)

                                Grid {
                                    id: tiles

                                    anchors.fill: parent
                                    columns: card.windows.length > 1 ? 2 : 1
                                    spacing: Theme.spacing.hair

                                    Repeater {
                                        model: card.windows

                                        Item {
                                            id: tile

                                            required property HyprlandToplevel modelData

                                            width: tiles.width / tiles.columns - 1
                                            height: card.windows.length > 2 ? tiles.height / 2 - 1 : tiles.height

                                            ScreencopyView {
                                                id: view

                                                anchors.fill: parent
                                                captureSource: tile.modelData.wayland
                                                live: cell.current || (cell.modelData?.active ?? false)
                                                paintCursor: false
                                            }

                                            // A hidden window redraws only when captured, so the first still is old.
                                            Timer {
                                                interval: Theme.duration.switcherStill
                                                running: view.hasContent && !view.live
                                                onTriggered: view.captureFrame()
                                            }

                                            ShaderEffectSource {
                                                anchors.fill: parent
                                                sourceItem: view
                                                hideSource: true
                                                mipmap: true
                                                smooth: true
                                                textureSize: view.hasContent ? view.sourceSize : Qt.size(width, height)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: card.windows.length === 0
                                    text: I18n.t("Empty")
                                    color: Theme.dim

                                    font {
                                        family: Theme.fontDisplay
                                        pixelSize: Theme.fontSize.large
                                        letterSpacing: Theme.tracking.wider
                                    }
                                }
                            }

                            Surface {
                                anchors.top: parent.top
                                anchors.right: parent.right
                                anchors.margins: Theme.spacing.medium
                                visible: card.windows.length > 1
                                width: Math.max(height, countText.implicitWidth + Theme.spacing.medium * 2)
                                height: countText.implicitHeight + Theme.spacing.small
                                radius: Theme.rounding.full
                                tone: Theme.bgTray

                                Text {
                                    id: countText

                                    anchors.centerIn: parent
                                    text: cell.modelData?.toplevels.values.length ?? 0
                                    color: Theme.fg

                                    font {
                                        family: Theme.font
                                        pixelSize: Theme.fontSize.normal
                                        weight: Theme.weight.medium

                                        features: ({
                                            tnum: 1
                                        })
                                    }
                                }
                            }
                        }

                        MouseArea {
                            onPositionChanged: mouse => {
                                if (win.pointerMoved(this, mouse.x, mouse.y))
                                    Switcher.point(cell.index);
                            }

                            onClicked: Switcher.click(cell.index)

                            anchors.fill: parent
                            hoverEnabled: true
                        }
                    }
                }
            }

            Column {
                id: caption

                readonly property var ws: Switcher.workspaces[Switcher.index] ?? null

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.spacing.extraSmall

                Text {
                    id: captionTitle

                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, win.width * Theme.switcher.captionWidth)
                    horizontalAlignment: Text.AlignHCenter
                    textFormat: Text.PlainText
                    text: win.titleOf(caption.ws)
                    color: Theme.fg

                    font {
                        family: Theme.fontDisplay
                        pixelSize: Theme.fontSize.extraLarge
                        weight: Theme.weight.bold
                    }

                    elide: Text.ElideRight

                    Behavior on text {
                        SequentialAnimation {
                            NumberAnimation {
                                target: captionTitle
                                property: "opacity"
                                to: 0
                                duration: Theme.duration.expressiveFastEffects / 2
                            }

                            PropertyAction {}

                            NumberAnimation {
                                target: captionTitle
                                property: "opacity"
                                to: 1
                                duration: Theme.duration.expressiveFastEffects
                            }
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter

                    text: {
                        const ws = caption.ws;
                        if (!ws)
                            return "";
                        const n = ws.toplevels.values.length;
                        return n === 1 ? "1 window" : n + " windows";
                    }

                    color: Theme.dim

                    font {
                        family: Theme.font
                        pixelSize: Theme.fontSize.normal
                        weight: Theme.weight.medium
                        letterSpacing: Theme.tracking.wider
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.spacing.small
                    visible: strip.count > 1

                    Repeater {
                        model: strip.count

                        Rectangle {
                            id: dot

                            required property int index
                            readonly property bool current: Switcher.index === index

                            width: current ? Theme.switcher.dotLong : Theme.switcher.dot
                            height: Theme.switcher.dot
                            radius: Theme.rounding.full
                            color: current ? Theme.fg : Theme.dim
                            opacity: current ? 1 : Theme.switcher.dotRest

                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.duration.expressiveFastSpatial
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Theme.curve.expressiveDefaultSpatial
                                }
                            }

                            Behavior on color {
                                ColorAnimation {
                                    duration: Theme.duration.expressiveFastEffects
                                }
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.duration.expressiveFastEffects
                                }
                            }
                        }
                    }
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    opacity: Switcher.pinned ? 1 : 0
                    text: I18n.t("Enter to switch  ·  Esc to close")
                    color: Theme.dim

                    font {
                        family: Theme.font
                        pixelSize: Theme.fontSize.small
                        letterSpacing: Theme.tracking.wider
                    }
                }
            }
        }
    }
}
