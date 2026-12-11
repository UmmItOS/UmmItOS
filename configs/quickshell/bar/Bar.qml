pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import ".."

PanelWindow {
    id: bar

    required property var modelData

    readonly property string home: Quickshell.env("HOME")

    screen: modelData

    WlrLayershell.namespace: "ummitos-bar"

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: Theme.barHeight
    color: Theme.bg

    component Cluster: Rectangle {
        default property alias content: inner.data

        implicitWidth: inner.implicitWidth + Theme.spacing.large * 2
        implicitHeight: Theme.bar.cluster
        radius: Theme.rounding.full
        color: "transparent"

        Surface {
            anchors.fill: parent
            radius: parent.radius
            tone: Theme.bgTray
        }

        RowLayout {
            id: inner

            anchors.centerIn: parent
            spacing: Theme.spacing.large
        }
    }

    SystemClock {
        id: clock

        precision: SystemClock.Seconds
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.spacing.large
        anchors.rightMargin: Theme.spacing.large
        spacing: Theme.spacing.large

        Workspaces {
            Layout.alignment: Qt.AlignVCenter
        }

        Bandwidth {
            Layout.alignment: Qt.AlignVCenter
        }

        NetInfo {
            Layout.alignment: Qt.AlignVCenter
        }

        Cluster {
            Layout.alignment: Qt.AlignVCenter

            BarButton {
                onClicked: Toolbox.toggle()

                Layout.alignment: Qt.AlignVCenter
                icon: "keyboard_double_arrow_right"
                label: Toolbox.open ? "Hide tools" : "Show tools"
                rotation: Toolbox.open ? 180 : 0

                Behavior on rotation {
                    enabled: Toolbox.ready

                    NumberAnimation {
                        duration: Theme.duration.expressiveDefaultSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.curve.emphasized
                    }
                }
            }

            Item {
                id: fold

                property real progress: Toolbox.open ? 1 : 0

                Layout.alignment: Qt.AlignVCenter
                implicitWidth: tools.implicitWidth * progress
                implicitHeight: tools.implicitHeight
                clip: true
                visible: progress > 0

                Behavior on progress {
                    enabled: Toolbox.ready

                    NumberAnimation {
                        duration: Theme.duration.expressiveDefaultSpatial
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Toolbox.open ? Theme.curve.emphasizedDecel : Theme.curve.emphasizedAccel
                    }
                }

                RowLayout {
                    id: tools

                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.spacing.large
                    opacity: fold.progress
                    layer.enabled: opacity < 1

                    layer.effect: MotionBlur {
                        settled: tools.opacity
                    }

                    transform: Translate {
                        x: -(1 - fold.progress) * Theme.spacing.extraLarge
                    }

                    BarButton {
                        onClicked: Quickshell.execDetached(["kitty"])

                        icon: "terminal"
                        label: "Terminal"
                    }

                    BarButton {
                        onClicked: WorkspaceTidy.tidy()

                        icon: "format_list_numbered"
                        label: WorkspaceTidy.needed ? "Tidy workspaces" : "Workspaces are already tidy"
                        enabled: WorkspaceTidy.needed
                        opacity: WorkspaceTidy.needed ? 1 : Theme.disabledOpacity

                        Behavior on opacity {
                            FastFade {}
                        }
                    }

                    BarButton {
                        onClicked: Updates.update()

                        icon: "system_update_alt"
                        label: "Update UmmItOS"
                        badge: Updates.count > 0
                    }

                    WallpaperShuffle {}

                    BarButton {
                        onClicked: Wallpapers.pickerOpen = !Wallpapers.pickerOpen

                        icon: "grid_view"
                        label: "Wallpapers"
                    }

                    BarButton {
                        onClicked: Cheatsheet.open = !Cheatsheet.open

                        icon: "keyboard"
                        label: "Keyboard shortcuts"
                    }

                    BarButton {
                        onClicked: Scan.start(bar.screen)

                        icon: Scan.scanning ? "" : "qr_code_scanner"
                        label: "Scan QR codes"

                        Spinner {
                            anchors.centerIn: parent
                            visible: Scan.scanning
                        }
                    }

                    AccentPicker {}

                    WeatherPicker {}

                    FileHistory {}
                }
            }
        }

        FileWatch {
            Layout.alignment: Qt.AlignVCenter
        }

        HogWatch {
            Layout.alignment: Qt.AlignVCenter
        }

        Item {
            Layout.fillWidth: true
        }

        Cluster {
            Layout.alignment: Qt.AlignVCenter

            Tray {}

            Network {}

            Bluetooth {}

            BarButton {
                onClicked: Notifs.panelOpen = !Notifs.panelOpen

                icon: Notifs.dnd ? "notifications_off" : Notifs.history.count > 0 ? "notifications_active" : "notifications"
                label: "Notifications"
                baseColor: Notifs.dnd ? Theme.dim : Theme.fg
            }

            Volume {}

            Battery {}
        }

        BarButton {
            onClicked: Settings.toggle()

            Layout.alignment: Qt.AlignVCenter
            icon: "settings"
            label: "Settings"
        }

        BarButton {
            onClicked: Session.open = !Session.open

            Layout.alignment: Qt.AlignVCenter
            icon: "power_settings_new"
            label: "Power"
        }
    }

    MediaMini {
        anchors.right: clockColumn.left
        anchors.rightMargin: Theme.spacing.large
        anchors.verticalCenter: parent.verticalCenter
    }

    MicMini {
        id: mic

        anchors.left: clockColumn.right
        anchors.leftMargin: Theme.spacing.large
        anchors.verticalCenter: parent.verticalCenter
    }

    Row {
        anchors.left: mic.right
        anchors.leftMargin: Theme.spacing.large
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.spacing.large

        MicNote {
            anchors.verticalCenter: parent.verticalCenter
        }

        RecordingPill {
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    ColumnLayout {
        id: clockColumn

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: -Theme.spacing.hair

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: Qt.formatDateTime(clock.date, "HH:mm:ss")
            color: Theme.fg

            font {
                family: Theme.fontDisplay
                pixelSize: Theme.fontSize.larger
                bold: true

                features: ({
                    tnum: 1
                })
            }
        }

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: clock.date.toLocaleString(I18n.locale, I18n.t("ddd d MMM"))
            color: Theme.dim

            font {
                family: Theme.font
                pixelSize: Theme.fontSize.small
                weight: Theme.weight.medium
                letterSpacing: Theme.tracking.wide
            }
        }

        TapHandler {
            onTapped: Dashboard.toggleTab(0)
        }

        HoverHandler {
            id: clockHover
        }

        Tip {
            anchorItem: clockColumn
            rows: [
                {
                    glyph: "calendar_month",
                    text: clock.date.toLocaleString(I18n.locale, I18n.t("dddd, d MMMM yyyy"))
                },
                {
                    glyph: "dashboard",
                    text: I18n.t("Click to open the dashboard")
                }
            ]
            wanted: clockHover.hovered && !Dashboard.open
        }
    }
}
