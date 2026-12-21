pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: page

    property bool lost: false
    property var found: []
    property var picks: ({})
    property var pending: null
    property real freed: 0

    readonly property var kinds: [
        {
            key: "pacman",
            icon: "inventory_2",
            title: I18n.t("Pacman downloads"),
            hint: I18n.t("Old versions and removed packages in /var/cache/pacman. The newest version of each installed package stays.")
        },
        {
            key: "paru",
            icon: "deployed_code",
            title: I18n.t("AUR builds (paru)"),
            hint: I18n.t("AUR sources and built packages in ~/.cache/paru. Fetched again at the next AUR build.")
        },
        {
            key: "docker",
            icon: "layers",
            title: I18n.t("Docker images, build cache and networks"),
            hint: I18n.t("Images and networks no container uses, and the build cache. Containers and volumes stay.")
        },
        {
            key: "npm",
            icon: "package_2",
            title: I18n.t("npm cache"),
            hint: I18n.t("Downloaded packages in ~/.npm.")
        },
        {
            key: "pip",
            icon: "extension",
            title: I18n.t("pip cache"),
            hint: I18n.t("Downloaded wheels in ~/.cache/pip.")
        },
        {
            key: "cargo",
            icon: "inventory",
            title: I18n.t("Cargo crates"),
            hint: I18n.t("Downloaded crates in ~/.cargo/registry/cache.")
        },
        {
            key: "go",
            icon: "memory",
            title: I18n.t("Go build cache"),
            hint: I18n.t("Compiled packages in ~/.cache/go-build.")
        },
        {
            key: "yarn",
            icon: "package",
            title: I18n.t("Yarn cache"),
            hint: I18n.t("Downloaded packages in ~/.cache/yarn.")
        },
        {
            key: "electron",
            icon: "desktop_windows",
            title: I18n.t("Electron downloads"),
            hint: I18n.t("Electron builds that tools fetched, in ~/.cache/electron.")
        },
        {
            key: "thumbnails",
            icon: "image",
            title: I18n.t("Thumbnails"),
            hint: I18n.t("Small pictures the file manager made, in ~/.cache/thumbnails.")
        }
    ]

    readonly property var rows: found.map(f => Object.assign({}, kinds.find(k => k.key === f.key), f)).filter(r => r.title)
    readonly property var chosen: rows.filter(r => picks[r.key] ?? true)
    readonly property real total: rows.reduce((sum, r) => sum + r.bytes, 0)
    readonly property real chosenBytes: chosen.reduce((sum, r) => sum + r.bytes, 0)
    readonly property bool needsPassword: chosen.some(r => r.sudo)
    readonly property bool watching: Settings.open && visible
    readonly property string result: cleaning.running ? "cleaning" : scan.running ? "checking" : lost ? "lost" : rows.length > 0 ? "found" : "clear"

    // the shell's own copy first, then the linked one in ~/script
    readonly property string find: 'd=$(readlink -f "$1"); shift; for s in "$d/../../script/misc/cache.sh" "$HOME/script/misc/cache.sh"; do [ -x "$s" ] && exec "$s" "$@"; done'

    function check(): void {
        lost = false;
        scan.running = false;
        scan.running = true;
    }

    function pick(key: string, on: bool): void {
        const next = Object.assign({}, picks);
        next[key] = on;
        picks = next;
    }

    function clean(): void {
        if (cleaning.running || chosen.length === 0)
            return;
        pending = {
            keys: chosen.map(r => r.key),
            bytes: chosenBytes
        };
        freed = 0;
        cleaning.command = ["kitty", "-e", "sh", "-c", find + '; printf "\\ncache.sh was not found.\\nPress Enter to close. "; read -r _', "sh", Quickshell.shellDir, "clean"].concat(pending.keys);
        cleaning.running = true;
        // the settings overlay holds the keyboard exclusively, so the password would never reach the terminal
        Settings.open = false;
    }

    onWatchingChanged: if (watching && !cleaning.running)
        check()

    spacing: Theme.spacing.large

    Process {
        id: scan

        onExited: code => {
            if (code !== 0) {
                page.found = [];
                page.pending = null;
                page.lost = true;
            }
        }

        command: ["sh", "-c", page.find + "; exit 127", "sh", Quickshell.shellDir, "scan"]

        stdout: StdioCollector {
            onStreamFinished: {
                page.found = text.split("\n").filter(l => l !== "").map(l => l.split("\t")).map(([key, bytes, sudo]) => ({
                            key: key,
                            bytes: Number(bytes),
                            sudo: sudo === "1"
                        }));
                if (page.pending) {
                    const left = page.rows.filter(r => page.pending.keys.includes(r.key)).reduce((sum, r) => sum + r.bytes, 0);
                    page.freed = Math.max(0, page.pending.bytes - left);
                    page.pending = null;
                }
            }
        }
    }

    Process {
        id: cleaning

        onExited: page.check()
    }

    StatusHeader {
        busy: page.result === "checking"
        icon: page.result === "clear" ? "check_circle" : page.result === "lost" ? "search_off" : page.result === "cleaning" ? "terminal" : "cleaning_services"
        tone: page.result === "clear" ? Theme.good : page.result === "lost" ? Theme.warn : Theme.accentText

        title: {
            switch (page.result) {
            case "checking":
                return I18n.t("Looking for caches");
            case "clear":
                return I18n.t("No caches to clean");
            case "cleaning":
                return I18n.t("Cleaning in the terminal");
            case "lost":
                return I18n.t("Cache script not found");
            default:
                return I18n.t("%1 in caches").arg(Settings.size(page.total));
            }
        }

        hint: {
            switch (page.result) {
            case "checking":
                return I18n.t("Measuring package, build and download caches");
            case "clear":
                return page.freed > 0 ? I18n.t("Freed %1").arg(Settings.size(page.freed)) : I18n.t("Every cache this page knows is empty.");
            case "cleaning":
                return I18n.t("Type your password in the terminal if it asks, then press Enter there.");
            case "lost":
                return I18n.t("Open the health check (Super+H) and link the scripts.");
            default:
                return page.freed > 0 ? I18n.t("Freed %1 last time").arg(Settings.size(page.freed)) : I18n.t("Tap a row to choose. Caches come back when something needs them.");
            }
        }

        Action {
            onClicked: page.check()

            icon: "refresh"
            label: I18n.t("Check again")
            enabled: page.result !== "checking" && page.result !== "cleaning"
        }
    }

    SettingsList {
        id: list

        model: ScriptModel {
            values: page.rows
            objectProp: "key"
        }

        delegate: FlyoutRow {
            id: row

            required property var modelData
            readonly property bool on: page.picks[row.modelData?.key ?? ""] ?? true

            width: list.width
            implicitHeight: body.implicitHeight + Theme.spacing.medium * 2
            enabled: page.result !== "cleaning"
            scale: press.pressed ? Theme.pressScale : 1

            Behavior on scale {
                PressAnim {}
            }

            RowLayout {
                id: body

                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: Theme.spacing.medium
                    rightMargin: Theme.spacing.medium
                }

                spacing: Theme.spacing.medium

                MaterialIcon {
                    text: row.on ? "check_box" : "check_box_outline_blank"
                    color: row.on ? Theme.accentText : Theme.dim
                    size: Theme.icon.small
                    fill: row.on ? 1 : 0

                    Behavior on color {
                        FastColor {}
                    }
                }

                MaterialIcon {
                    text: row.modelData?.icon ?? ""
                    color: row.hovered ? row.ink : row.inkDim
                    size: Theme.icon.small

                    Behavior on color {
                        FastColor {}
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData?.title ?? ""
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: row.ink
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize.smaller
                        font.weight: Theme.weight.medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData?.hint ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: row.inkDim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize.small
                    }
                }

                MaterialIcon {
                    visible: (row.modelData?.sudo ?? false)
                    text: "lock"
                    color: Theme.dim
                    size: Theme.icon.small
                }

                Text {
                    text: Settings.size(row.modelData?.bytes ?? 0)
                    textFormat: Text.PlainText
                    color: row.on ? Theme.accentText : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.small

                    Behavior on color {
                        FastColor {}
                    }
                }
            }

            TapHandler {
                id: press

                onTapped: page.pick(row.modelData?.key ?? "", !row.on)
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            visible: page.result === "clear"
            spacing: Theme.spacing.small

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "verified"
                color: Theme.dim
                size: Theme.icon.extraLarge
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("Nothing to clean")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: page.result === "found" || page.result === "cleaning"
        spacing: Theme.spacing.large

        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: (page.chosen.length === 1 ? I18n.t("1 chosen · %1").arg(Settings.size(page.chosenBytes)) : I18n.t("%1 chosen · %2").arg(page.chosen.length).arg(Settings.size(page.chosenBytes))) + (page.needsPassword ? " · " + I18n.t("asks for your password") : "")
            elide: Text.ElideRight
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
            opacity: confirm.armed ? 0 : 1

            Behavior on opacity {
                FastFade {}
            }
        }

        ConfirmButton {
            id: confirm

            onConfirmed: page.clean()

            icon: "cleaning_services"
            label: I18n.t("Clean the chosen caches")
            hint: I18n.t("Open the terminal to clean?")
            enabled: page.result === "found" && page.chosen.length > 0
            opacity: enabled ? 1 : Theme.disabledOpacity
        }
    }
}
