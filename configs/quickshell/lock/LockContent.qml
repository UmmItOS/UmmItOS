import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Effects
import QtMultimedia
import "../bar"
import "../desktop"
import ".."
import "../wake"

Item {
    id: root

    required property string screenName
    property bool live: false

    property real haze: 0
    property bool snapping: false

    function at(fraction: real): real {
        return -fraction * height;
    }

    function enter(): void {
        snapping = true;
        haze = 0;
        snapping = false;
        begin.restart();
    }

    Component.onCompleted: enter()

    Behavior on haze {
        enabled: !root.snapping

        NumberAnimation {
            duration: Lock.unlocking ? Theme.duration.expressiveDefaultSpatial : Theme.duration.extraLarge
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Lock.unlocking ? Theme.curve.emphasizedAccel : Theme.curve.standardDecel
        }
    }

    Timer {
        id: begin

        property int tries: 0

        onTriggered: {
            if ((wall.status !== Image.Ready && tries < Theme.lock.maxFrames) || tries < Theme.lock.settleFrames) {
                tries++;
                restart();
                return;
            }
            tries = 0;
            root.haze = 1;
        }

        interval: Theme.duration.frame
    }

    Connections {
        function onUnlockingChanged(): void {
            if (Lock.unlocking)
                root.haze = 0;
            else if (Lock.shown)
                root.haze = 1;
        }

        function onShownChanged(): void {
            if (Lock.shown && !Lock.unlocking)
                root.enter();
        }

        target: Lock
    }

    Image {
        id: wall

        anchors.fill: parent
        source: Wallpapers.current ? "file://" + Wallpapers.current : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: root.width
        sourceSize.height: root.height
        visible: false
    }

    MultiEffect {
        anchors.fill: parent
        source: wall
        blurEnabled: true
        blurMax: Theme.lock.blurMax
        blur: Theme.lock.blur
        contrast: Theme.lock.contrast
    }

    Rectangle {
        anchors.fill: parent
        color: "black"
        opacity: Theme.lock.veil
    }

    Image {
        anchors.fill: parent
        source: Lock.shot > 0 && root.screenName !== "" ? Lock.shotOf(root.screenName) : ""
        cache: true
        fillMode: Image.PreserveAspectCrop
        opacity: 1 - root.haze
    }

    Item {
        anchors.fill: parent
        opacity: root.haze

        component Shade: MultiEffect {
            required property int size
            required property int passes

            shadowEnabled: true
            shadowColor: "black"
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
            blurMax: Theme.lock.shadowBlurMax
            shadowBlur: Math.min(1, size * passes / Theme.lock.shadowBlurMax)
            shadowOpacity: passes > 1 ? 1 : Theme.lock.shadowOpacity
            shadowScale: Theme.lock.shadowScale
        }

        Row {
            anchors {
                top: parent.top
                right: parent.right
                margins: parent.width * Theme.lock.margin
            }

            spacing: Theme.spacing.small
            layer.enabled: true

            layer.effect: Shade {
                size: Theme.lock.shadow
                passes: Theme.lock.shadowPasses
            }

            Battery {
                id: battery
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: battery.full ? I18n.t("full") : battery.charging ? I18n.t("charging") : !battery.low ? "" : battery.pct < Theme.battery.critical ? I18n.t("critical") : I18n.t("low")
                visible: text !== ""
                color: Theme.lock.dateInk
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.lock.battery
                font.weight: Theme.weight.bold
            }
        }

        SystemClock {
            id: clock

            precision: SystemClock.Minutes
        }

        Connections {
            function onWoke(): void {
                clock.enabled = false;
                clock.enabled = true;
            }

            target: Wake
        }

        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.at(Theme.lock.dateAt)
            text: clock.date.toLocaleString(I18n.locale, I18n.t("dddd, MMMM d"))
            color: Theme.lock.dateInk
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.lock.date
            font.weight: Theme.weight.medium
        }

        LockSpectrum {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: clockText.baseline
            anchors.bottomMargin: -Theme.lock.spectrumDrop
            width: parent.width * Theme.lock.spectrumWidth
            height: parent.height * Theme.lock.spectrumHeight
        }

        Text {
            id: clockText

            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.at(Theme.lock.clockAt)
            text: Qt.formatDateTime(clock.date, "HH:mm")
            color: "white"
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.lock.clock
            font.weight: Font.Light
            layer.enabled: true

            layer.effect: Shade {
                size: Theme.lock.shadowClock
                passes: Theme.lock.shadowPasses
            }
        }

        ClippingRectangle {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.at(Theme.lock.avatarAt)
            width: Theme.lock.avatar
            height: width
            radius: width / 2
            color: Theme.bgAlt
            border.width: Theme.lock.ring
            border.color: Theme.lock.ringInk
            layer.enabled: true

            layer.effect: Shade {
                size: Theme.lock.shadow
                passes: Theme.lock.shadowPasses
            }

            Image {
                anchors.fill: parent
                source: Lock.face
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: width * 2
                sourceSize.height: height * 2
            }
        }

        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.at(Theme.lock.userAt)
            textFormat: Text.PlainText
            text: Settings.veil(Quickshell.env("USER"))
            color: Theme.lock.userInk
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.lock.user
            font.weight: Theme.weight.medium
            layer.enabled: true

            layer.effect: Shade {
                size: Theme.lock.shadowText
                passes: Theme.lock.shadowPasses
            }
        }

        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: root.at(Theme.lock.hintAt)
            text: I18n.t("Enter your password to unlock")
            color: Theme.lock.hintInk
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.lock.hint
            layer.enabled: true

            layer.effect: Shade {
                size: Theme.lock.shadowText
                passes: 1
            }
        }
    }

    WeatherCard {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: parent.width * Theme.lock.margin
        wanted: true
        fadeSelf: false
        opacity: root.haze * (Weather.ready ? 1 : 0)
    }

    MediaCard {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: parent.width * Theme.lock.margin
        wanted: true
        fadeSelf: false
        opacity: root.haze * (playing ? 1 : 0)
    }

    Rectangle {
        id: field

        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.at(Theme.lock.fieldAt)
        width: parent.width * Theme.lock.fieldWidth
        height: Theme.lock.field
        radius: height / 2
        opacity: root.haze * (input.text === "" && !Lock.failed && !Lock.checking ? 0 : 1)
        color: Lock.checking ? Theme.lock.glassStrong : Lock.failed ? Theme.lock.failed : Theme.lock.glass

        transform: Translate {
            id: shake
        }

        Behavior on opacity {
            NumberAnimation {
                duration: field.opacity < 0.5 ? Theme.duration.expressiveFastEffects : Theme.duration.extraLarge
            }
        }

        Behavior on color {
            FastColor {}
        }

        SequentialAnimation {
            id: no

            NumberAnimation {
                target: shake
                property: "x"
                to: Theme.spacing.medium
                duration: Theme.duration.shake[0]
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curve.standard
            }

            NumberAnimation {
                target: shake
                property: "x"
                to: -Theme.spacing.medium
                duration: Theme.duration.shake[1]
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curve.standard
            }

            NumberAnimation {
                target: shake
                property: "x"
                to: Theme.spacing.small
                duration: Theme.duration.shake[2]
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curve.standard
            }

            NumberAnimation {
                target: shake
                property: "x"
                to: 0
                duration: Theme.duration.shake[3]
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.curve.standard
            }
        }

        Connections {
            function onWrong(): void {
                no.restart();
            }

            target: Lock
        }

        TextInput {
            id: input

            Component.onCompleted: forceActiveFocus()

            Keys.onReturnPressed: {
                Lock.submit(text);
                text = "";
            }

            Keys.onEscapePressed: {
                if (text === "" && Lock.previewing)
                    Lock.preview();
                else
                    text = "";
            }

            anchors.fill: parent
            anchors.leftMargin: Theme.spacing.large
            anchors.rightMargin: Theme.spacing.large
            focus: true
            echoMode: TextInput.Password
            horizontalAlignment: TextInput.AlignHCenter
            verticalAlignment: TextInput.AlignVCenter
            color: "transparent"
            font.pixelSize: Theme.fontSize.larger
            font.letterSpacing: Theme.spacing.extraSmall
            enabled: !Lock.checking
            cursorDelegate: Item {}
        }

        Row {
            readonly property int fits: Math.max(1, Math.floor((field.width - Theme.spacing.large * 2 + spacing) / (Theme.spacing.medium + spacing)))

            anchors.centerIn: parent
            spacing: Theme.spacing.small

            Repeater {
                model: Math.min(input.text.length, parent.fits)

                Rectangle {
                    id: dot

                    Component.onCompleted: scale = 1

                    width: Theme.spacing.medium
                    height: width
                    radius: width / 2
                    color: "white"
                    scale: 0

                    Behavior on scale {
                        SpringAnimation {
                            spring: Theme.spring.stiffness
                            damping: Theme.spring.dotDamping
                        }
                    }
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: input.text === "" && Lock.failed
            text: I18n.t("Wrong password · attempt %1").arg(Lock.attempts)
            color: "white"
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.normal
        }
    }

    Item {
        id: alarm

        anchors.fill: parent
        visible: opacity > 0
        opacity: Lock.intruder ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.duration.expressiveDefaultSpatial
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, Theme.lock.alarmShade)
        }

        Item {
            id: glow

            anchors.fill: parent

            SequentialAnimation on opacity {
                running: alarm.visible
                loops: Animation.Infinite

                NumberAnimation {
                    to: 1
                    duration: Theme.lock.flashOn
                }
                NumberAnimation {
                    to: Theme.lock.flashLow
                    duration: Theme.lock.flashOff
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    to: 1
                    duration: Theme.lock.flashOn
                }
                NumberAnimation {
                    to: Theme.lock.flashLow
                    duration: Theme.lock.flashRest
                    easing.type: Easing.OutQuad
                }
            }

            Rectangle {
                anchors.fill: parent
                color: Qt.alpha(Theme.urgent, Theme.lock.alarmWash)
            }

            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                height: Theme.lock.alarmEdge
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop {
                        position: 0
                        color: Qt.alpha(Theme.urgent, Theme.lock.alarmGlow)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.alpha(Theme.urgent, 0)
                    }
                }
            }
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: Theme.lock.alarmEdge
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop {
                        position: 0
                        color: Qt.alpha(Theme.urgent, 0)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.alpha(Theme.urgent, Theme.lock.alarmGlow)
                    }
                }
            }
            Rectangle {
                anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                width: Theme.lock.alarmEdge
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0
                        color: Qt.alpha(Theme.urgent, Theme.lock.alarmGlow)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.alpha(Theme.urgent, 0)
                    }
                }
            }
            Rectangle {
                anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                width: Theme.lock.alarmEdge
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop {
                        position: 0
                        color: Qt.alpha(Theme.urgent, 0)
                    }
                    GradientStop {
                        position: 1
                        color: Qt.alpha(Theme.urgent, Theme.lock.alarmGlow)
                    }
                }
            }

        }

        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * Theme.lock.alarmTop
            spacing: Theme.spacing.medium
            scale: Theme.popScale + (1 - Theme.popScale) * alarm.opacity

            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "warning"
                color: Theme.urgent
                size: Theme.icon.huge
                fill: 1
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: I18n.t("Unauthorised access")
                color: Theme.urgent
                font.family: Theme.fontDisplay
                font.pixelSize: Theme.fontSize.huge
                font.weight: Theme.weight.bold
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: I18n.t("You are being recorded. The owner of this computer will see it.")
                color: "white"
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.larger
            }

            ClippingRectangle {
                id: frame

                readonly property real arrived: Lock.recording ? 1 : 0
                property real shown: arrived

                anchors.horizontalCenter: parent.horizontalCenter
                scale: Theme.popScale + (1 - Theme.popScale) * shown
                layer.enabled: shown < 1
                layer.effect: MotionBlur {
                    settled: frame.shown
                }

                Behavior on shown {
                    NumberAnimation {
                        duration: Theme.duration.expressiveDefaultSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curve.emphasizedDecel
                    }
                }

                width: Theme.lock.alarmPhoto
                height: width * 3 / 4
                radius: Theme.rounding.large
                color: Qt.alpha(Theme.urgent, Theme.lock.alarmDim)

                VideoOutput {
                    id: shot

                    anchors.fill: parent
                    fillMode: VideoOutput.PreserveAspectCrop
                    visible: false
                }

                Binding {
                    target: Lock
                    property: "cameraView"
                    value: shot
                    when: root.live && Lock.intruder
                    restoreMode: Binding.RestoreNone
                }

                MultiEffect {
                    anchors.fill: parent
                    source: shot
                    saturation: Theme.lock.cctvSaturation
                    contrast: Theme.lock.cctvContrast
                    brightness: Theme.lock.cctvBright
                    colorization: Theme.lock.cctvTintMix
                    colorizationColor: Theme.lock.cctvTint
                    opacity: Lock.recording ? 1 : 0

                    Behavior on opacity {
                        NumberAnimation {
                            duration: Theme.duration.expressiveFastEffects
                        }
                    }
                }

                Canvas {
                    anchors.fill: parent
                    visible: Lock.recording
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        ctx.fillStyle = Qt.rgba(0, 0, 0, Theme.lock.scanAlpha);
                        for (let y = 0; y < height; y += Theme.lock.scanGap)
                            ctx.fillRect(0, y, width, 1);
                    }
                }

                Row {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: Theme.spacing.small
                    spacing: Theme.spacing.extraSmall
                    visible: Lock.recording

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.spacing.small
                        height: width
                        radius: width / 2
                        color: Theme.urgent

                        SequentialAnimation on opacity {
                            running: alarm.visible
                            loops: Animation.Infinite

                            NumberAnimation {
                                to: 0
                                duration: Theme.lock.recBlink
                            }
                            NumberAnimation {
                                to: 1
                                duration: Theme.lock.recBlink
                            }
                        }
                    }

                    Text {
                        textFormat: Text.PlainText
                        text: "REC"
                        color: "white"
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSize.small
                        font.weight: Theme.weight.bold
                    }
                }

                MaterialIcon {
                    anchors.centerIn: parent
                    visible: !Lock.recording
                    text: "photo_camera"
                    color: "white"
                    size: Theme.icon.huge
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: I18n.t("Recorded at %1").arg(Lock.intruderAt)
                color: "white"
                opacity: Theme.lock.alarmGlow
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.normal
                font.features: ({
                        tnum: 1
                    })
            }
        }
    }

    WakeCurtain {
        anchors.fill: parent
        dark: Wake.dark
    }
}
