pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import ".."

OverlayWindow {
    id: win

    property point from: Qt.point(width / 2, height / 2)
    property point to: from
    property bool dragging: false
    property bool pressed: false
    property bool snap: false
    property var cutting: null
    property real release: 0
    property string pendingGeometry: ""

    property real phase: 0
    property real zoom: 1
    property real tx: 0
    property real ty: 0
    property real haze: 0

    readonly property real rootWidth: Theme.spacing.medium + Theme.spacing.hair
    readonly property real tipWidth: Theme.screenshot.tendrilTip

    property real sprout: 0

    readonly property int sproutDelay: Theme.duration.expressiveSlowEffects
    readonly property int sproutDuration: Theme.duration.extraLarge + Theme.duration.small

    readonly property real selX: Math.min(from.x, to.x)
    readonly property real selY: Math.min(from.y, to.y)
    readonly property real selW: Math.abs(to.x - from.x)
    readonly property real selH: Math.abs(to.y - from.y)

    readonly property string mode: Screenshot.mode
    property var picked: null

    readonly property var boxes: Screenshot.windows.map(b => ({
                x: b.x - (win.screen?.x ?? 0),
                y: b.y - (win.screen?.y ?? 0),
                w: b.w,
                h: b.h,
                title: b.title,
                address: b.address
            }))

    function toScreenX(v: real): real {
        return (v - tx) / zoom;
    }

    function toScreenY(v: real): real {
        return (v - ty) / zoom;
    }

    function zoomAt(px: real, py: real, steps: real): void {
        const z = Math.max(1, Math.min(Theme.screenshot.zoomMax, zoom * Math.pow(Theme.screenshot.zoomStep, steps)));
        const w = screen?.width ?? width, h = screen?.height ?? height;
        tx = Math.max(w - w * z, Math.min(0, px - (px - tx) * z / zoom));
        ty = Math.max(h - h * z, Math.min(0, py - (py - ty) * z / zoom));
        zoom = z;
    }

    function tendril(ax: real, ay: real, cx: real, cy: real, t0: real, seed: real, grow: real): list<point> {
        const x1 = ax + (cx - ax) * Theme.screenshot.bendX, y1 = ay;
        const x2 = cx, y2 = ay + (cy - ay) * Theme.screenshot.bendY;
        const reach = Math.hypot(cx - ax, cy - ay);
        const sway = Math.min(Theme.screenshot.swayMax, reach * Theme.screenshot.sway);
        const n = Theme.screenshot.tendrilSegments;
        const left = [], right = [];
        for (let i = 0; i <= n; i++) {
            const t = Math.max(0.001, grow) * i / n, u = 1 - t;
            const bx = u * u * u * ax + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t * cx;
            const by = u * u * u * ay + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t * cy;
            let dx = 3 * u * u * (x1 - ax) + 6 * u * t * (x2 - x1) + 3 * t * t * (cx - x2);
            let dy = 3 * u * u * (y1 - ay) + 6 * u * t * (y2 - y1) + 3 * t * t * (cy - y2);
            const d = Math.hypot(dx, dy) || 1;
            const nx = -dy / d, ny = dx / d;
            const wave = sway * Math.sin(Math.PI * t) * Math.sin(2 * Math.PI * (Theme.screenshot.waves * t - t0) + seed);
            const half = (rootWidth * u + tipWidth * t) / 2;
            const px = bx + nx * wave, py = by + ny * wave;
            left.push(Qt.point(px + nx * half, py + ny * half));
            right.push(Qt.point(px - nx * half, py - ny * half));
        }
        return left.concat(right.reverse());
    }

    function anchorOf(sx: real, corner: real): real {
        return sx + (corner - sx) * release;
    }

    function frame(b: var): void {
        from = Qt.point(b.x, b.y);
        to = Qt.point(b.x + b.w, b.y + b.h);
    }

    function boxAt(x: real, y: real): var {
        return boxes.find(b => x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h) ?? null;
    }

    function pick(b: var): void {
        if (!b)
            return;
        picked = b;
        frame(b);
    }

    function focusFirst(b: var): void {
        if (!b)
            return;
        const pad = Theme.spacing.extraLarge;
        snap = true;
        frame({
            x: b.x - pad,
            y: b.y - pad,
            w: b.w + pad * 2,
            h: b.h + pad * 2
        });
        snap = false;
        Qt.callLater(() => pick(b));
    }

    function wholeScreen(): void {
        frame({
            x: 0,
            y: 0,
            w: screen?.width ?? width,
            h: screen?.height ?? height
        });
        settleThenCommit.restart();
    }

    function commit(): void {
        if (finishing.running || !win.shown)
            return;
        if (mode === "window" && !picked)
            return;
        if (selW < Theme.screenshot.minSelection || selH < Theme.screenshot.minSelection) {
            wholeScreen();
            return;
        }
        const x = Math.round(win.screen.x + toScreenX(selX));
        const y = Math.round(win.screen.y + toScreenY(selY));
        pendingGeometry = `${x},${y} ${Math.round(selW / zoom)}x${Math.round(selH / zoom)}`;
        finishing.start();
    }

    function cutFailed(): void {
        cutFallback.stop();
        if (!cutting)
            return;
        cutting = null;
        Screenshot.region(pendingGeometry);
    }

    onBoxesChanged: {
        if (shown && mode === "window" && !picked)
            focusFirst(boxes[0] ?? null);
    }

    onShownChanged: {
        if (!shown) {
            finishing.stop();
            settleThenCommit.stop();
            cutFallback.stop();
            cutting = null;
        }
    }

    onOpened: {
        cutting = null;
        if (!visible) {
            frozen.captureFrame();
            haze = 0;
        }
        hazeIn.restart();
        sprout = 0;
        sproutIn.restart();
        zoom = 1;
        tx = ty = 0;
        finishing.stop();
        settleThenCommit.stop();
        release = 0;
        dragging = false;
        picked = null;
        pressed = false;
        from = to = Qt.point((screen?.width ?? width) / 2, (screen?.height ?? height) / 2);
        scope.forceActiveFocus();
        if (mode === "window")
            Qt.callLater(() => focusFirst(boxes[0] ?? null));
    }

    shown: Screenshot.open
    blurIn: false
    name: "screenshot"
    screen: Screenshot.screen ?? Quickshell.screens[0]

    component Corner: QtObject {
        required property real tx
        required property real ty
        property real x: tx
        property real y: ty

        Behavior on x {
            enabled: !win.snap && win.mode === "window"

            SpringAnimation {
                spring: Theme.spring.stiffness
                damping: Theme.spring.damping
            }
        }

        Behavior on y {
            enabled: !win.snap && win.mode === "window"

            SpringAnimation {
                spring: Theme.spring.stiffness
                damping: Theme.spring.damping
            }
        }
    }

    NumberAnimation {
        id: hazeIn

        target: win
        property: "haze"
        to: 1
        duration: Theme.duration.extraLarge * 2
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Theme.curve.standardDecel
    }

    NumberAnimation on phase {
        running: win.visible && !Theme.calm
        from: 0
        to: 1
        duration: Theme.duration.sway
        loops: Animation.Infinite
    }

    SequentialAnimation {
        id: sproutIn

        PauseAnimation {
            duration: win.sproutDelay
        }

        NumberAnimation {
            target: win
            property: "sprout"
            from: 0
            to: 1
            duration: win.sproutDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curve.standard
        }
    }

    Timer {
        id: settleThenCommit

        onTriggered: win.commit()

        interval: win.sproutDelay + win.sproutDuration + Theme.duration.shotSettle
    }

    SequentialAnimation {
        id: finishing

        NumberAnimation {
            target: win
            property: "release"
            from: 0
            to: 1
            duration: Theme.duration.expressiveDefaultSpatial
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.curve.emphasized
        }

        ScriptAction {
            script: {
                const top = win.mode === "window" && win.picked ? Hyprland.toplevels.values.find(t => t && (t.address === win.picked.address || "0x" + t.address === win.picked.address)) : null;
                if (top?.wayland) {
                    win.cutting = {
                        toplevel: top.wayland,
                        w: win.picked.w,
                        h: win.picked.h
                    };
                    cutFallback.restart();
                } else
                    Screenshot.region(win.pendingGeometry);
            }
        }
    }

    Corner {
        id: tl

        tx: win.selX
        ty: win.selY
    }

    Corner {
        id: tr

        tx: win.selX + win.selW
        ty: win.selY
    }

    Corner {
        id: bl

        tx: win.selX
        ty: win.selY + win.selH
    }

    Corner {
        id: br

        tx: win.selX + win.selW
        ty: win.selY + win.selH
    }

    FocusScope {
        id: scope

        Keys.onEscapePressed: Screenshot.open = false
        Keys.onReturnPressed: win.commit()

        anchors.fill: parent
        focus: true
        opacity: Math.min(1, win.reveal)

        ScreencopyView {
            id: frozen

            anchors.fill: parent
            captureSource: win.screen
            live: false
            visible: false
        }

        MultiEffect {
            anchors.fill: parent

            transform: [
                Scale {
                    xScale: win.zoom
                    yScale: win.zoom
                },
                Translate {
                    x: win.tx
                    y: win.ty
                }
            ]

            source: frozen
            blurEnabled: true
            blurMax: Theme.screenshot.blurMax
            blur: win.haze * (1 - win.release) * (win.mode === "window" ? Theme.screenshot.blurWindow : Theme.screenshot.blur)
        }

        Item {
            x: tl.x
            y: tl.y
            width: Math.max(0, br.x - tl.x)
            height: Math.max(0, br.y - tl.y)
            clip: true

            ShaderEffectSource {
                x: win.tx - parent.x
                y: win.ty - parent.y
                width: frozen.width * win.zoom
                height: frozen.height * win.zoom
                sourceItem: frozen
            }
        }

        Item {
            anchors.fill: parent
            opacity: 1 - win.release

            Rectangle {
                width: parent.width
                height: tl.y
                color: Theme.scrim(Theme.shade.outside)
            }

            Rectangle {
                y: bl.y
                width: parent.width
                height: parent.height - bl.y
                color: Theme.scrim(Theme.shade.outside)
            }

            Rectangle {
                y: tl.y
                width: tl.x
                height: bl.y - tl.y
                color: Theme.scrim(Theme.shade.outside)
            }

            Rectangle {
                x: tr.x
                y: tr.y
                width: parent.width - tr.x
                height: br.y - tr.y
                color: Theme.scrim(Theme.shade.outside)
            }
        }

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            component Thread: ShapePath {
                id: thread

                required property real sx
                required property real sy
                required property QtObject corner
                property real seed: 0

                readonly property real ax: win.anchorOf(sx, corner.x)
                readonly property real ay: win.anchorOf(sy, corner.y)

                strokeColor: "transparent"
                strokeWidth: 0
                fillColor: Theme.accentText

                PathPolyline {
                    path: win.tendril(thread.ax, thread.ay, thread.corner.x, thread.corner.y, win.phase, thread.seed, win.sprout)
                }
            }

            Thread {
                sx: 0
                sy: 0
                corner: tl
                seed: 0
            }

            Thread {
                sx: win.width
                sy: 0
                corner: tr
                seed: 1.7
            }

            Thread {
                sx: 0
                sy: win.height
                corner: bl
                seed: 3.1
            }

            Thread {
                sx: win.width
                sy: win.height
                corner: br
                seed: 4.6
            }

            ShapePath {
                strokeColor: Theme.accentText
                strokeWidth: win.tipWidth
                fillColor: "transparent"
                startX: tl.x
                startY: tl.y

                PathLine {
                    x: tr.x
                    y: tr.y
                }

                PathLine {
                    x: br.x
                    y: br.y
                }

                PathLine {
                    x: bl.x
                    y: bl.y
                }

                PathLine {
                    x: tl.x
                    y: tl.y
                }
            }
        }

        Repeater {
            model: [tl, tr, bl, br]

            Rectangle {
                required property QtObject modelData
                required property int index

                readonly property real arrived: {
                    const x = Math.max(0, Math.min(1, (win.sprout - Theme.screenshot.cornersAt) / (1 - Theme.screenshot.cornersAt)));
                    return x * x * (3 - 2 * x);
                }

                x: modelData.x - width / 2
                y: modelData.y - height / 2
                scale: (1 + Theme.screenshot.cornerPulse * Math.sin(2 * Math.PI * (win.phase * 2) + index)) * arrived
                width: Theme.spacing.medium
                height: width
                radius: width / 2
                color: Theme.accentText
            }
        }

        Rectangle {
            visible: (win.dragging || win.mode === "window") && win.selW > 0
            opacity: 1 - win.release
            x: Math.min(Math.max(bl.x, Theme.spacing.large), parent.width - width - Theme.spacing.large)
            y: Math.min(bl.y + Theme.spacing.medium, parent.height - height - Theme.spacing.large)
            implicitWidth: sizeText.implicitWidth + Theme.spacing.medium * 2
            implicitHeight: sizeText.implicitHeight + Theme.spacing.small
            radius: height / 2
            color: Theme.bgTray

            Text {
                id: sizeText

                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: win.mode === "window" && win.picked ? win.picked.title : Math.round(win.selW) + " × " + Math.round(win.selH)
                color: Theme.fg
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller

                font.features: ({
                        tnum: 1
                    })
            }
        }

        Text {
            anchors {
                bottom: parent.bottom
                horizontalCenter: parent.horizontalCenter
                bottomMargin: Theme.spacing.extraLarge
            }

            visible: !win.dragging
            text: win.mode === "window" ? I18n.t("Point at a window  ·  Click or Enter to take it  ·  Esc to cancel") : I18n.t("Drag to select  ·  Click or Enter for the whole screen  ·  Esc to cancel")
            color: Theme.fg
            opacity: Theme.screenshot.hint
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.normal
        }

        MouseArea {
            onPressed: mouse => {
                win.pressed = true;
                if (win.mode === "window")
                    return;
                win.from = Qt.point(mouse.x, mouse.y);
                win.to = win.from;
                win.dragging = true;
            }

            onPositionChanged: mouse => {
                if (win.mode === "window") {
                    const b = win.boxAt(mouse.x, mouse.y);
                    if (b && b !== win.picked)
                        win.pick(b);
                } else {
                    if (win.dragging)
                        win.to = Qt.point(mouse.x, mouse.y);
                    else
                        win.from = win.to = Qt.point(mouse.x, mouse.y);
                }
            }

            onWheel: wheel => {
                if (win.mode !== "window")
                    win.zoomAt(wheel.x, wheel.y, wheel.angleDelta.y / 120);
            }

            onReleased: mouse => {
                if (!win.pressed)
                    return;
                if (win.mode === "window") {
                    const b = win.boxAt(mouse.x, mouse.y);
                    if (!b)
                        return;
                    win.pick(b);
                }
                win.commit();
            }

            anchors.fill: parent
            hoverEnabled: true

            cursorShape: win.mode === "window" ? Qt.PointingHandCursor : Qt.CrossCursor
            enabled: !finishing.running
        }
    }

    Timer {
        id: cutFallback

        onTriggered: win.cutFailed()

        interval: Theme.duration.cutLimit
    }

    ClippingRectangle {
        id: cutter

        x: -width - Theme.spacing.extraLarge
        width: win.cutting?.w ?? 1
        height: win.cutting?.h ?? 1
        visible: win.cutting !== null
        radius: Theme.rounding.largeIncreased
        color: "transparent"

        ScreencopyView {
            onStopped: win.cutFailed()

            onHasContentChanged: {
                if (!hasContent || !win.cutting)
                    return;
                const file = Screenshot.newFile();
                const ok = cutter.grabToImage(result => {
                    if (!win.cutting)
                        return;
                    cutFallback.stop();
                    result.saveToFile(file);
                    win.cutting = null;
                    Screenshot.open = false;
                    Screenshot.saved(file);
                });
                if (!ok)
                    win.cutFailed();
            }

            anchors.fill: parent
            captureSource: win.cutting?.toplevel ?? null
            live: false
        }
    }
}
