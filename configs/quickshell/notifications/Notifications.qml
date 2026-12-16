pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts
import ".."

Scope {
    id: root

    property var cards: []
    property int serial: 0

    function show(n: Notification): void {
        if (!root.cards.some(e => e.n === n))
            n.closed.connect(() => root.cards = root.cards.filter(e => e.n !== n || e.detached));
        root.cards = root.cards.concat([{
                key: root.serial++,
                n: n,
                detached: false,
                time: Qt.formatDateTime(new Date(), "HH:mm"),
                kept: root.snapshot(n)
            }]).slice(-Theme.notification.max);
    }

    function drop(entry: var): void {
        root.cards = root.cards.filter(e => e !== entry);
    }

    function snapshot(n: Notification): var {
        return {
            appName: n.appName,
            summary: n.summary,
            body: Notifs.safeBody(n.body),
            image: n.image,
            appIcon: n.appIcon,
            critical: n.urgency === NotificationUrgency.Critical
        };
    }

    function chime(notification: Notification): void {
        const app = (notification.appName || "").toLowerCase();
        const entry = (notification.desktopEntry || "").toLowerCase();
        const hints = notification.hints ?? {};
        const discord = ["vesktop", "discord"].some(a => app.includes(a) || entry.includes(a));
        const ownSound = !discord && !hints["x-ummitos-chime"] && (["telegram", "telegramdesktop", "org.telegram.desktop"].some(a => app.includes(a) || entry.includes(a)) || hints["suppress-sound"] || hints["sound-file"] || hints["sound-name"]);
        const charging = app === "battery" && notification.summary === I18n.t("Charging");
        let sound = "";
        if (app === "screenshot")
            sound = "screenshot";
        else if (["color picker", "screen recording", "update", "wi-fi", "bluetooth", "clipboard", "packages", "privacy"].includes(app))
            sound = "notice";
        else if (!ownSound && !charging)
            sound = "notification";
        if (sound !== "" && !Notifs.dnd)
            Sounds.play(sound);
    }

    NotificationServer {
        id: server

        onNotification: notification => {
            root.chime(notification);
            if (!notification.transient)
                Notifs.record(notification);
            notification.tracked = !Notifs.dnd;
            if (notification.tracked)
                root.show(notification);
        }

        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        imageSupported: true
        keepOnReload: false
    }

    PanelWindow {
        id: toasts

        readonly property int toastWidth: Theme.notification.width
        readonly property real screenWidth: screen?.width ?? Theme.fallbackScreen.width
        readonly property real fullHeight: (screen?.height ?? Theme.fallbackScreen.height) - Theme.barHeight - Theme.spacing.small * 2
        readonly property real columnRight: screenWidth - Theme.spacing.medium
        readonly property real columnLeft: columnRight - toastWidth + Theme.spacing.medium * 2

        readonly property real clearance: {
            if (Notifs.panelOpen)
                return Math.min(Theme.notification.width, columnLeft - Theme.spacing.medium);
            const f = Notifs.flyout;
            if (!f || Notifs.flyoutScreen !== (screen?.name ?? "") || Notifs.flyoutRight <= columnLeft)
                return 0;
            const needed = columnRight - Notifs.flyoutLeft + Theme.spacing.small;
            return Math.max(0, Math.min(needed, columnLeft - Theme.spacing.medium));
        }

        readonly property real used: Math.min(list.height, Math.max(list.contentHeight, list.contentItem.childrenRect.y + list.contentItem.childrenRect.height - list.contentY))
        // not list.count: an unmapped ListView may not update it
        readonly property bool occupied: root.cards.length > 0
        // the window is as big as the cards, since Hyprland blurs all of it: grows at once, shrinks when they have left
        property real heldUsed: 0
        property real heldClearance: 0

        function fit(): void {
            if (used >= heldUsed && clearance >= heldClearance)
                settle();
            else
                shrink.restart();
            heldUsed = Math.max(heldUsed, used);
            heldClearance = Math.max(heldClearance, clearance);
        }

        function settle(): void {
            shrink.stop();
            heldUsed = used;
            heldClearance = clearance;
        }

        onUsedChanged: fit()
        onClearanceChanged: fit()
        onOccupiedChanged: if (!occupied)
            linger.restart()

        WlrLayershell.namespace: "ummitos-notifications"

        anchors {
            top: true
            right: true
        }

        exclusionMode: ExclusionMode.Ignore
        margins.top: Theme.barHeight + Theme.spacing.small
        margins.right: Theme.spacing.small
        // Hyprland blurs this whole surface every frame while it is mapped, even empty: 165 Hz fell to 82
        visible: occupied || linger.running
        implicitWidth: toastWidth + heldClearance
        implicitHeight: Math.min(fullHeight, heldUsed + Theme.spacing.medium * 2)
        color: "transparent"

        mask: Region {
            x: list.x
            y: list.y
            width: list.width
            height: toasts.used
        }

        Binding {
            target: Notifs
            property: "toastHeight"
            value: list.count > 0 ? toasts.used : 0
        }

        Binding {
            target: Notifs
            property: "toastScreen"
            value: toasts.screen?.name ?? ""
        }

        // long enough for the last card's remove transition
        Timer {
            id: linger

            interval: Theme.duration.second
        }

        Timer {
            id: shrink

            onTriggered: toasts.settle()

            interval: Theme.duration.second
        }

        ListView {
            id: list

            anchors {
                top: parent.top
                right: parent.right
                margins: Theme.spacing.medium
                rightMargin: Theme.spacing.medium + toasts.clearance
            }

            width: toasts.toastWidth - Theme.spacing.medium * 2
            // not the window's height, which follows the cards
            height: toasts.fullHeight - Theme.spacing.medium * 2
            spacing: Theme.spacing.small
            interactive: false

            model: ScriptModel {
                values: root.cards
            }

            delegate: Rectangle {
                id: card

                required property var modelData
                property bool detached: modelData?.detached ?? false
                readonly property Notification live: detached ? null : modelData?.n ?? null
                property var kept: modelData?.kept ?? ({})
                property bool gone: false

                readonly property bool critical: card.kept.critical ?? false
                readonly property string appIcon: Notifs.iconFor(card.kept.appIcon ?? "")
                readonly property string time: card.modelData?.time ?? ""
                readonly property var defaultAction: card.live?.actions?.find(a => a.identifier === "default") ?? null

                readonly property real timeout: card.live?.expireTimeout ?? -1

                function close(expire: bool): void {
                    if (card.gone)
                        return;
                    card.gone = true;
                    if (card.detached)
                        root.drop(card.modelData);
                    else if (expire)
                        card.live?.expire();
                    else
                        card.live?.dismiss();
                }

                function alive(): bool {
                    return card.live !== null && card.live.appName !== undefined;
                }

                function keep(): void {
                    card.kept = card.modelData.kept = root.snapshot(card.live);
                }

                function changed(): void {
                    if (!card.alive())
                        return;
                    const n = card.live;
                    const progress = n.hints.value !== undefined;
                    if (!progress && (n.summary !== card.kept.summary || Notifs.safeBody(n.body) !== card.kept.body)) {
                        card.detached = card.modelData.detached = true;
                        if (!n.transient)
                            Notifs.record(n);
                        root.chime(n);
                        root.show(n);
                    } else {
                        card.keep();
                    }
                }

                Component.onCompleted: {
                    if (!card.detached && !card.alive())
                        root.drop(card.modelData);
                }

                width: list.width
                implicitHeight: body.implicitHeight + Theme.spacing.large * 2
                radius: Theme.rounding.extraLarge
                color: Theme.scrim(Theme.panelTint)

                layer.enabled: opacity < 1

                layer.effect: MotionBlur {
                    settled: card.opacity
                }

                Connections {
                    function onSummaryChanged(): void {
                        Qt.callLater(card.changed);
                    }

                    function onBodyChanged(): void {
                        Qt.callLater(card.changed);
                    }

                    function onImageChanged(): void {
                        Qt.callLater(card.changed);
                    }

                    function onClosed(): void {
                        card.gone = true;
                    }

                    target: card.live
                    ignoreUnknownSignals: true
                }

                HoverHandler {
                    id: hover
                }

                MouseArea {
                    onClicked: {
                        if (card.gone)
                            return;
                        const action = card.defaultAction;
                        action?.invoke();
                        if (!action || card.live?.resident)
                            card.close(false);
                    }

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                }

                Timer {
                    onTriggered: card.close(true)

                    running: !card.gone && !hover.hovered && !Screenshot.holding && (card.detached || card.live !== null && !card.critical && card.timeout !== 0)
                    interval: card.timeout > 0 ? card.timeout : Theme.duration.toast
                }

                ColumnLayout {
                    id: body

                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: Theme.spacing.large
                    }

                    spacing: Theme.spacing.extraSmall

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Theme.spacing.small

                        IconImage {
                            id: icon

                            implicitSize: Theme.icon.tiny
                            source: card.appIcon
                            visible: status === Image.Ready
                        }

                        MaterialIcon {
                            visible: !icon.visible
                            text: "notifications"
                            color: Theme.dim
                            size: Theme.icon.small
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: I18n.t(card.kept.appName ?? "")
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize.small
                            font.weight: Theme.weight.medium
                            font.letterSpacing: Theme.tracking.wide
                            elide: Text.ElideRight
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: card.time
                            color: Theme.dim
                            font.family: Theme.font

                            font.features: ({
                                tnum: 1
                            })

                            font.pixelSize: Theme.fontSize.small
                        }

                        MaterialIcon {
                            text: "close"
                            color: hover.hovered ? Theme.fg : Theme.dim
                            size: Theme.icon.small

                            Behavior on color {
                                FastColor {}
                            }

                            MouseArea {
                                onClicked: card.close(false)

                                anchors.fill: parent
                                anchors.margins: -Theme.hitSlop
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.spacing.extraSmall
                        textFormat: Text.PlainText
                        text: card.kept.summary ?? ""
                        color: card.critical ? Theme.urgent : Theme.accentText
                        font.family: Theme.fontDisplay
                        font.pixelSize: Theme.fontSize.larger
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Text {
                        onLinkActivated: link => Notifs.openLink(link)

                        Layout.fillWidth: true
                        text: card.kept.body ?? ""
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize.normal
                        textFormat: Text.StyledText
                        wrapMode: Text.Wrap
                        maximumLineCount: Theme.notification.lines
                        elide: Text.ElideRight
                        visible: text !== ""
                    }

                    ClippingRectangle {
                        Layout.topMargin: Theme.spacing.small
                        implicitWidth: Theme.control.thumbWidth
                        implicitHeight: Theme.control.thumbHeight
                        radius: Theme.rounding.medium
                        color: Theme.bgTray
                        visible: (card.kept.image ?? "") !== "" && preview.status !== Image.Error

                        Image {
                            id: preview

                            anchors.fill: parent
                            source: card.kept.image ?? ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: Theme.control.thumbWidth * 2
                            sourceSize.height: Theme.control.thumbHeight * 2
                            opacity: status === Image.Ready ? 1 : 0

                            Behavior on opacity {
                                FastFade {}
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Theme.spacing.small
                        spacing: Theme.spacing.small
                        visible: card.live?.actions?.some(a => a.identifier !== "default") ?? false

                        Repeater {
                            model: card.live?.actions?.filter(a => a.identifier !== "default") ?? []

                            Rectangle {
                                id: action

                                required property var modelData

                                Layout.fillWidth: true
                                Layout.maximumWidth: implicitWidth
                                implicitWidth: Math.ceil(measure.advanceWidth) + Theme.spacing.large * 2
                                implicitHeight: Theme.control.field
                                radius: Theme.rounding.full
                                color: actionHover.hovered ? Theme.accentText : Theme.bgTray

                                Behavior on color {
                                    FastColor {}
                                }

                                HoverHandler {
                                    id: actionHover
                                }

                                TextMetrics {
                                    id: measure

                                    text: label.text
                                    font: label.font
                                }

                                Text {
                                    id: label

                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, action.width - Theme.spacing.large * 2)
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: action.modelData.text
                                    color: actionHover.hovered ? Theme.scrim(1) : Theme.fg
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSize.smaller
                                }

                                MouseArea {
                                    onClicked: action.modelData.invoke()

                                    anchors.fill: parent
                                }
                            }
                        }
                    }
                }
            }

            add: Transition {
                id: entrance

                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Theme.duration.expressiveDefaultEffects
                }

                NumberAnimation {
                    property: "x"
                    from: Theme.notification.slide
                    duration: Theme.duration.expressiveDefaultSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.emphasizedDecel
                }
            }

            remove: Transition {
                NumberAnimation {
                    property: "opacity"
                    to: 0
                    duration: Theme.duration.expressiveFastEffects
                }

                NumberAnimation {
                    property: "x"
                    to: Theme.notification.slide
                    duration: Theme.duration.expressiveFastSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.emphasizedAccel
                }
            }

            displaced: Transition {
                NumberAnimation {
                    property: "y"
                    duration: Theme.duration.expressiveFastSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.standard
                }

                NumberAnimation {
                    properties: "opacity"
                    to: 1
                    duration: Theme.duration.expressiveFastEffects
                }

                NumberAnimation {
                    properties: "x"
                    to: 0
                    duration: Theme.duration.expressiveFastSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.emphasizedDecel
                }
            }

            Behavior on anchors.rightMargin {
                NumberAnimation {
                    duration: Theme.duration.expressiveDefaultSpatial
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Theme.curve.expressiveDefaultSpatial
                }
            }
        }
    }
}
