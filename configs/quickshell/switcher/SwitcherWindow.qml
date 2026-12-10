pragma ComponentBehavior: Bound

import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import ".."

OverlayWindow {
    id: win

    // 0 is the grid, 1 the card at full screen.
    property real zoom: 0
    property Item focusCell: null
    property bool armed: false
    property rect zoomCard: Qt.rect(0, 0, 1, 1)

    readonly property real zoomW: zoomCard.width + ((win.screen?.width ?? width) - zoomCard.width) * zoom
    readonly property real zoomScale: zoomW / zoomCard.width
    readonly property real zoomX: zoomCard.x + (-stage.x - zoomCard.x) * zoom
    readonly property real zoomY: zoomCard.y + (-stage.y - zoomCard.y) * zoom

    // Moves the row so the chosen card sits in the middle.
    function shiftFor(index: int, count: int, cell: real, gap: real): real {
        return ((count - 1) / 2 - index) * (cell + gap);
    }

    // How whole a card of the strip is, by its distance from the chosen one.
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

    // Called a frame late, once the grid is laid out.
    function zoomFrom(start: real): void {
        const c = focusCell;
        if (c) {
            const r = c.mapToItem(stage, 0, 0, c.width, c.height);
            zoomCard = Qt.rect(r.x, r.y, Math.max(1, r.width), Math.max(1, r.height));
        }
        zoomAnim.stop();
        zoom = start;
        zoomAnim.to = start === 1 ? 0 : 1;
        zoomAnim.start();
    }

    onOpened: {
        scope.forceActiveFocus();
        // The first position is not a slide.
        armed = false;
        Qt.callLater(() => armed = true);
        // Reset, or the next Alt+Tab opens as one giant card.
        zoomAnim.stop();
        if (Switcher.overviewing) {
            zoom = 1;
            Qt.callLater(() => zoomFrom(1));
        } else {
            zoom = 0;
            // A stale overview picture must not cover Alt+Tab's zoom.
            Switcher.startId = -1;
        }
    }

    onShownChanged: {
        if (!shown)
            zoomFrom(0);
    }

    shown: Switcher.open
    name: "switcher"
    scrim: Switcher.overviewing ? Theme.shade.light : Theme.shade.heavy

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
            const a = Switcher.act(event.key, event.modifiers, Switcher.pinned, Switcher.overviewing ? grid.columns : 1);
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
                // release(), not commit(): it respects the pin.
                Switcher.release();
                event.accepted = true;
            }
        }

        opacity: Math.min(1, win.reveal)
        scale: Theme.popScale + (1 - Theme.popScale) * win.reveal

        anchors.fill: parent
        focus: true

        // Holding Alt, a click is easier than a key.
        Surface {
            id: pin

            opacity: Switcher.overviewing ? 1 - win.zoom : 0
            visible: opacity > 0
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Theme.spacing.extraLarge
            implicitWidth: pinRow.implicitWidth + Theme.spacing.large * 2
            implicitHeight: Theme.control.pill
            radius: Theme.rounding.full
            tone: Switcher.pinned ? Theme.accent : Theme.bgTray

            Behavior on tone {
                ColorAnimation {
                    duration: Theme.duration.expressiveFastEffects
                }
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.duration.expressiveFastEffects
                }
            }

            Row {
                id: pinRow

                anchors.centerIn: parent
                spacing: Theme.spacing.small

                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "push_pin"
                    color: Switcher.pinned ? Theme.accentOn : Theme.fg
                    fill: Switcher.pinned ? 1 : 0
                    size: Theme.icon.small
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Switcher.pinned ? I18n.t("Pinned") : I18n.t("Keep open")
                    color: Switcher.pinned ? Theme.accentOn : Theme.fg

                    font {
                        family: Theme.font
                        pixelSize: Theme.fontSize.normal
                        weight: Theme.weight.medium
                        letterSpacing: Theme.tracking.wide
                    }
                }
            }

            MouseArea {
                onClicked: Switcher.pinned = !Switcher.pinned

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
            }
        }

        // Full-resolution picture over the zoomed card; the live one is small.
        Image {
            onStatusChanged: {
                if (status === Image.Ready || status === Image.Error)
                    Switcher.reveal();
            }

            x: stage.x + win.zoomX
            y: stage.y + win.zoomY
            width: win.zoomCard.width * win.zoomScale
            height: win.zoomCard.height * win.zoomScale
            z: 1
            source: Switcher.shotReady ? Switcher.shotUrl : ""
            cache: false
            // Decoded off the UI thread while the overview waits to open.
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            visible: win.zoom > 0 && Switcher.index === Switcher.startIndex
            opacity: Math.min(1, win.zoom * Theme.switcher.shotFade)
        }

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

            Column {
                id: grid

                // Rows by hand, so a short last row is centred.
                readonly property int count: Math.max(1, Switcher.workspaces.length)
                // Alt+Tab is one row that slides; the overview is the grid.
                readonly property bool strip: !Switcher.overviewing
                readonly property int columns: strip ? count : count <= Theme.switcher.columns ? count : count <= Theme.switcher.wideAfter ? Theme.switcher.columns : Theme.switcher.maxColumns
                readonly property int rows: Math.ceil(count / columns)

                readonly property int roomWide: (win.width - Theme.spacing.extraLarge * 4) / columns - spacing
                readonly property int roomTall: (win.height - caption.implicitHeight - Theme.spacing.extraLarge * 3 - Theme.spacing.extraLarge * 2) / rows - spacing
                readonly property int cellWidth: strip ? Math.min(win.width * Theme.switcher.heroWidth, roomTall / Theme.switcher.aspect) : Math.min(Theme.switcher.cellMax, roomWide, roomTall / Theme.switcher.aspect)
                // Sliding the row, never laying it out again.
                property real shift: strip ? win.shiftFor(Switcher.index, count, cellWidth, spacing) : 0
                readonly property int cellHeight: cellWidth * Theme.switcher.aspect

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.spacing.large

                transform: Translate {
                    x: grid.shift
                }

                Behavior on shift {
                    enabled: win.armed

                    NumberAnimation {
                        duration: Theme.duration.expressiveDefaultSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curve.emphasizedDecel
                    }
                }

                Repeater {
                    model: grid.rows

                    Row {
                        id: cardRow

                        required property int index

                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Theme.spacing.large

                        Repeater {
                            model: Switcher.workspaces.slice(cardRow.index * grid.columns, (cardRow.index + 1) * grid.columns)

                            Item {
                                id: cell

                                required property HyprlandWorkspace modelData
                                required property int index

                                readonly property int slot: cardRow.index * grid.columns + index
                                readonly property bool current: Switcher.index === slot
                                // Too far to be seen: not captured.
                                readonly property bool far: grid.strip && Math.abs(slot - Switcher.index) > Theme.switcher.reach

                                width: grid.cellWidth
                                height: grid.cellHeight

                                Binding {
                                    target: win
                                    property: "focusCell"
                                    value: cell
                                    when: cell.current
                                    // Two cells swap in no set order.
                                    restoreMode: Binding.RestoreNone
                                }

                                // Hyprland's own border: dark for a card, the gradient for the chosen one.
                                HyprRing {
                                    anchors.fill: card
                                    anchors.margins: -Theme.hyprBorder.width
                                    radius: card.radius + Theme.hyprBorder.width
                                    colours: Theme.hyprBorder.inactive
                                    visible: grid.strip
                                }

                                HyprRing {
                                    anchors.fill: card
                                    anchors.margins: -Theme.hyprBorder.width
                                    radius: card.radius + Theme.hyprBorder.width
                                    colours: Theme.hyprBorder.active
                                    visible: grid.strip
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

                                    readonly property bool current: cell.current
                                    // Empty while unmapped: each entry is a live capture.
                                    readonly property var windows: cell.modelData && !cell.far && (win.visible || Switcher.warming) ? [...cell.modelData.toplevels.values].slice(0, Theme.switcher.previews) : []

                                    // Grows by its inset, not `scale`, which magnified the glow layer.
                                    anchors.fill: parent
                                    anchors.margins: current ? 0 : grid.strip ? cell.width * Theme.switcher.sideInset : Theme.spacing.largeIncreased
                                    radius: Theme.rounding.extraLarge
                                    tone: Theme.bgAlt

                                    opacity: grid.strip || current ? 1 : Theme.switcher.dimOverview

                                    // Off while zooming: a scaled layer magnifies pixels.
                                    layer.enabled: card.current && Switcher.overviewing && win.zoom < 0.01

                                    layer.effect: MultiEffect {
                                        shadowEnabled: Switcher.overviewing
                                        shadowColor: Theme.accentText
                                        shadowBlur: 1
                                        shadowOpacity: 1
                                        shadowVerticalOffset: 0
                                        shadowHorizontalOffset: 0
                                    }

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Theme.duration.expressiveDefaultEffects
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Theme.curve.expressiveDefaultEffects
                                        }
                                    }

                                    Behavior on anchors.margins {
                                        NumberAnimation {
                                            duration: Theme.duration.expressiveFastSpatial
                                            easing.type: Easing.BezierSpline
                                            easing.bezierCurve: Theme.curve.expressiveDefaultSpatial
                                        }
                                    }

                                    // The strip's cards recede by darkening: opacity would show the blurred desktop through them.
                                    Rectangle {
                                        z: 1
                                        anchors.fill: parent
                                        radius: card.radius
                                        color: Theme.scrim(1)
                                        opacity: grid.strip ? (1 - win.levelFor(cell.slot - Switcher.index, Theme.switcher.fall, Theme.switcher.floor)) * Theme.switcher.veil : 0

                                        Behavior on opacity {
                                            NumberAnimation {
                                                duration: Theme.duration.expressiveDefaultEffects
                                                easing.type: Easing.BezierSpline
                                                easing.bezierCurve: Theme.curve.expressiveDefaultEffects
                                            }
                                        }
                                    }

                                    // An unrendered workspace returns its last frame; a compositor limit.
                                    ClippingRectangle {
                                        anchors.fill: parent
                                        anchors.margins: Theme.spacing.small
                                        radius: card.radius - Theme.spacing.small
                                        color: Theme.scrim(grid.strip ? Theme.shade.stage : Theme.shade.light)

                                        Grid {
                                            id: tiles

                                            anchors.fill: parent
                                            columns: card.windows.length > 1 ? 2 : 1
                                            spacing: Theme.spacing.hair

                                            Repeater {
                                                model: card.windows

                                                // Mipmapped, or a 3x shrink leaves text soft.
                                                Item {
                                                    id: tile

                                                    required property HyprlandToplevel modelData

                                                    width: tiles.width / tiles.columns - 1
                                                    height: card.windows.length > 2 ? tiles.height / 2 - 1 : tiles.height

                                                    ScreencopyView {
                                                        id: view

                                                        anchors.fill: parent
                                                        captureSource: tile.modelData.wayland
                                                        live: true
                                                        paintCursor: false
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
                                    // Only real pointer movement changes the selection.
                                    onPositionChanged: mouse => {
                                        if (win.pointerMoved(this, mouse.x, mouse.y))
                                            Switcher.index = cell.slot;
                                    }

                                    onClicked: {
                                        Switcher.index = cell.slot;
                                        Switcher.commit();
                                    }

                                    anchors.fill: parent
                                    hoverEnabled: true
                                }
                            }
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
                    // Against the window, not the grid, to avoid a cycle.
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
                    visible: grid.strip && grid.count > 1

                    Repeater {
                        model: grid.count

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
                    // Opacity, not visibility, so the line stays reserved.
                    opacity: Switcher.pinned ? 1 : 0
                    text: Switcher.overviewing ? I18n.t("Pinned  ·  Enter to switch  ·  Esc to close") : I18n.t("Enter to switch  ·  Esc to close")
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

    Item {
        id: cornerRipple

        property real t: 1

        anchors.fill: parent
        visible: t < 1

        Connections {
            function onCornerHit(): void {
                rippleAnim.restart();
            }

            target: Switcher
        }

        NumberAnimation {
            id: rippleAnim

            target: cornerRipple
            property: "t"
            from: 0
            to: 1
            duration: Theme.duration.extraLarge
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curve.standardDecel
        }

        Repeater {
            model: Theme.switcher.rings

            Rectangle {
                required property int index

                // Each ring a step behind the one before.
                readonly property real k: Math.max(0, Math.min(1, cornerRipple.t * Theme.switcher.ringSpeed - index * Theme.switcher.ringStagger))

                x: -width / 2
                y: -height / 2
                width: Theme.switcher.ringReach * k
                height: width
                radius: width / 2
                color: "transparent"
                border.width: Theme.spacing.extraSmall * (1 - k) + 1
                border.color: Theme.accentText
                opacity: (1 - k) * Theme.switcher.ringOpacity
            }
        }
    }
}
