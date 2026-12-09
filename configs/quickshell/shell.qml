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
    // Singletons start only when read; the accent clock must run from the start.
    readonly property bool accentTimed: AccentTime.loaded
    // And the sounds, so their links exist to change before anything has played.
    readonly property string soundsDir: Sounds.dir
    // And the Wi-Fi counter, so a join is counted while nothing shows it.
    readonly property bool wifiCounted: WifiStats.loaded

    // Re-offer tray icons the new host lacks: some apps register only once.
    Component.onCompleted: Quickshell.execDetached(["sh", "-c", `
        sleep 1
        w="org.kde.StatusNotifierWatcher"
        reg=$(busctl --user get-property $w /StatusNotifierWatcher $w RegisteredStatusNotifierItems)
        for n in $(busctl --user list --no-legend | awk '{print $1}' | grep '^org.kde.StatusNotifierItem-'); do
            owner=$(busctl --user status "$n" | sed -n 's/^UniqueName=//p')
            case "$reg" in *"$n"*|*"\"$owner/"*) continue ;; esac
            busctl --user call $w /StatusNotifierWatcher $w RegisterStatusNotifierItem s "$n"
        done`])

    // One bar per connected screen. Plugging a monitor in adds one.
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

    // Plugging in plays the ripple.
    BatteryNotifier {
        onPluggedIn: ripple.play()
    }

    // Wi-Fi and Bluetooth coming and going.
    ConnectionNotifier {}
    // A window wanting attention on a workspace out of sight.
    UrgentNotifier {}
    MicNotifier {}
    // A battery sample a minute, for the battery screen.
    BatteryLog {}
    // No animations on a low battery that is not charging.
    PowerSave {}
    GreeterSync {}

    // A nudge once the last full upgrade is over a week old.
    UpdateReminder {}

    // The screen fading up from black after sleep.
    WakeWindow {}

    CopyToast {}

    ChargeRipple {
        id: ripple
    }

    NotificationPanel {}
}
