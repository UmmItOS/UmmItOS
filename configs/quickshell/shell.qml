//@ pragma UseQApplication
//@ pragma Env QML_DISABLE_DISTANCEFIELD=1

import Quickshell
import QtQuick
import "background"
import "charging"
import "cheatsheet"
import "convert"
import "record"
import "dashboard"
import "desktop"
import "displays"
import "doctor"
import "draw"
import "bar"
import "launcher"
import "lock"
import "notifications"
import "osd"
import "services"
import "screenshot"
import "scan"
import "session"
import "settings"
import "switcher"
import "sao"
import "power"
import "toast"
import "wake"

ShellRoot {
    readonly property bool accentTimed: AccentTime.loaded
    readonly property string soundsDir: Sounds.dir
    readonly property bool wifiCounted: WifiStats.loaded

    Component.onCompleted: Quickshell.execDetached(["sh", "-c", `
        sleep 1
        w="org.kde.StatusNotifierWatcher"
        reg=$(busctl --user get-property $w /StatusNotifierWatcher $w RegisteredStatusNotifierItems)
        for n in $(busctl --user list --no-legend | awk '{print $1}' | grep '^org.kde.StatusNotifierItem-'); do
            owner=$(busctl --user status "$n" | sed -n 's/^UniqueName=//p')
            case "$reg" in *"$n"*|*"\"$owner/"*) continue ;; esac
            busctl --user call $w /StatusNotifierWatcher $w RegisterStatusNotifierItem s "$n"
        done`])

    Variants {
        model: Quickshell.screens

        Bar {}
    }

    Background {}

    WallpaperPicker {}

    WallpaperBrowser {}

    LauncherWindow {}

    ClipboardWindow {}

    DashboardWindow {}

    SessionWindow {}

    WifiAskWindow {}

    SwitcherWindow {}

    Variants {
        model: Quickshell.screens

        HotCorner {}
    }

    SaoWindow {}

    PowerWindow {}

    Variants {
        model: Quickshell.screens

        SaoEdge {}
    }

    CheatsheetWindow {}

    ScreenshotWindow {}

    GalleryWindow {}

    DoctorWindow {}

    RecordWindow {}

    SettingsWindow {}

    DisplaysWindow {}

    ScanWindow {}

    ConvertWindow {}

    DrawWindow {}

    Widgets {}

    ActivateLinux {}

    FpsMeter {}

    LockScreen {}

    OsdWindow {}

    Notifications {}

    BatteryNotifier {
        onPluggedIn: ripple.play()
    }

    ConnectionNotifier {}
    UrgentNotifier {}
    MicNotifier {}
    BatteryLog {}
    PowerSave {}
    GreeterSync {}

    UpdateReminder {}

    WakeWindow {}

    CopyToast {}

    ChargeRipple {
        id: ripple
    }

    NotificationPanel {}
}
