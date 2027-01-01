pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: page

    property string result: "idle"
    property var pending: []
    property var lastUpgrade: null

    property var source: null

    readonly property int aurCount: pending.filter(p => p.startsWith("aur ")).length
    readonly property int daysSince: lastUpgrade ? Math.floor((Date.now() - lastUpgrade.getTime()) / 86400000) : -1
    readonly property bool stale: daysSince >= 7

    readonly property bool behind: (source?.behind ?? source?.back ?? "") !== ""
    readonly property int waiting: pending.length + (behind ? 1 : 0)
    readonly property bool askingRelease: where.running && where.fetch
    readonly property string status: result === "ok" && askingRelease ? "checking" : behind && (result === "ok" || result === "idle") ? "pending" : result

    readonly property bool watching: Settings.open && visible

    function check(): void {
        result = "checking";
        scan.running = false;
        scan.running = true;
        look(true);
    }

    function look(fetch: bool): void {
        where.fetch = fetch;
        where.running = false;
        where.running = true;
    }

    function ago(days: int): string {
        return days === 0 ? I18n.t("today") : days === 1 ? I18n.t("yesterday") : I18n.t("%1 days ago").arg(days);
    }

    function runUpdate(script: string, arg: string): void {
        if (upgrade.running)
            return;
        // setsid: the update restarts the shell, which would kill a direct child
        upgrade.command = ["setsid", "--fork", "--wait", "kitty", "-e", "sh", "-c", script, "sh", arg];
        upgrade.running = true;
        // Hyprland leaves the keyboard on this panel when a window opens, so no key would reach the terminal
        Settings.open = false;
    }

    function updateAll(): void {
        runUpdate('for s in "$(readlink -f "$1")/../../script/misc/update.sh" "$HOME/script/misc/update.sh"; do [ -x "$s" ] && exec "$s"; done; paru; printf "\\nPress Enter to close. "; read -r _', Quickshell.shellDir);
    }

    function updateUmmItOS(): void {
        runUpdate('"$HOME/script/misc/release.sh" update "$1"; printf "\\nPress Enter to close. "; read -r _', source.root);
    }

    onWatchingChanged: if (watching && !where.running)
        look(false)

    spacing: Theme.spacing.large

    Process {
        id: scan

        onExited: code => page.result = code === 4 ? "noTool" : code === 5 ? "offline" : page.pending.length > 0 ? "pending" : "ok"

        command: ["sh", "-c", `
            command -v checkupdates >/dev/null || exit 4
            out=$(checkupdates 2>/dev/null)
            [ $? -eq 1 ] && exit 5
            printf '%s\\n' "$out" | sed '/^$/d; s/^/repo /'
            command -v paru >/dev/null && paru -Qua 2>/dev/null | sed 's/^/aur /'
            exit 0`]

        stdout: StdioCollector {
            onStreamFinished: {
                const found = [];
                for (const line of text.split("\n")) {
                    const m = line.match(/^(repo|aur) (\S+) (\S+) -> (\S+)/);
                    if (m)
                        found.push(m.slice(1, 5).join(" "));
                }
                page.pending = found;
            }
        }
    }

    Process {
        id: where

        property bool fetch: false

        command: ["sh", "-c", `
            tac /var/log/pacman.log | grep -a -m1 'starting full system upgrade' | sed 's/^/last /'
            repo=$("$HOME/script/misc/doctor.sh" --repo)
            [ -e "$repo/.git" ] || exit 0
            echo "root $repo"
            echo "dirty $(git -C "$repo" status --porcelain --untracked-files=no | wc -l)"
            "$HOME/script/misc/release.sh" status "$repo" $1`, "sh", where.fetch ? "--fetch" : ""]

        stdout: StdioCollector {
            onStreamFinished: {
                const info = {};
                for (const line of text.split("\n")) {
                    const at = line.indexOf(" ");
                    const key = line.slice(0, at), value = line.slice(at + 1);
                    const last = line.match(/^last \[([^\]]+)([+-]\d\d)(\d\d)\]/);
                    if (last)
                        page.lastUpgrade = new Date(last[1] + last[2] + ":" + last[3]);
                    else if (key !== "")
                        info[key] = value;
                }
                page.source = info;
            }
        }
    }

    Process {
        id: upgrade

        onExited: {
            page.pending = [];
            page.result = "idle";
            page.look(true);
        }
    }

    StatusHeader {
        busy: page.status === "checking"
        icon: page.status === "idle" ? "update" : page.status === "ok" ? "check_circle" : page.status === "pending" ? "update" : page.status === "offline" ? "cloud_off" : "help"
        tone: page.status === "idle" ? (page.stale ? Theme.warn : Theme.dim) : page.status === "ok" && !page.stale ? Theme.good : page.status === "pending" ? Theme.accentText : Theme.warn

        title: {
            switch (page.status) {
            case "idle":
                return I18n.t("Updates not checked yet");
            case "checking":
                return I18n.t("Checking for updates");
            case "ok":
                return I18n.t("Up to date");
            case "pending":
                return page.waiting === 1 ? I18n.t("1 update available") : I18n.t("%1 updates available").arg(page.waiting);
            case "offline":
                return I18n.t("Could not reach the mirrors");
            default:
                return I18n.t("Cannot check for updates");
            }
        }

        hint: {
            if (page.result === "noTool")
                return I18n.t("checkupdates comes with pacman-contrib; the Packages page can install it.");
            if (page.result === "offline")
                return I18n.t("Check the network, then try again. Updating still works once it is back.");
            const parts = [];
            if (page.daysSince >= 0)
                parts.push(I18n.t("Last full upgrade %1").arg(page.ago(page.daysSince)));
            if (page.result === "pending" && page.aurCount > 0)
                parts.push(I18n.t("%1 from the AUR").arg(page.aurCount));
            return parts.join(" · ");
        }

        Action {
            onClicked: page.check()

            primary: page.status === "idle"
            icon: "refresh"
            label: I18n.t("Check all")
            enabled: page.status !== "checking" && !upgrade.running
        }

        Action {
            onClicked: page.updateAll()

            primary: page.pending.length > 0 || (page.stale && page.result !== "idle")
            icon: upgrade.running ? "hourglass_top" : "system_update_alt"
            label: upgrade.running ? I18n.t("Updating") : I18n.t("Update all")
            enabled: !upgrade.running
        }
    }

    Rectangle {
        id: card

        readonly property bool found: (page.source?.root ?? "") !== ""
        readonly property bool updatable: page.behind || !page.source?.have

        Layout.fillWidth: true
        implicitHeight: cardRow.implicitHeight + Theme.spacing.large * 2
        radius: Theme.rounding.large
        color: Theme.glass
        visible: page.source !== null
        opacity: visible ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.duration.expressiveDefaultEffects
            }
        }

        RowLayout {
            id: cardRow

            anchors {
                fill: parent
                margins: Theme.spacing.large
            }

            spacing: Theme.spacing.medium

            MaterialIcon {
                text: !card.found ? "warning" : page.behind ? "download" : "folder"
                color: !card.found ? Theme.warn : page.behind ? Theme.accentText : Theme.dim
                size: Theme.icon.normal
                fill: 1
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: card.found ? "UmmItOS · " + Settings.tilde(page.source.root) : "UmmItOS"
                    textFormat: Text.PlainText
                    elide: Text.ElideMiddle
                    color: Theme.fg
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.normal
                    font.weight: Theme.weight.medium
                }

                Text {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    color: card.found ? Theme.dim : Theme.warn
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.small

                    text: {
                        const s = page.source;
                        if (!card.found)
                            return I18n.t("The UmmItOS folder was not found");
                        const parts = [s.have ? I18n.t("Version %1").arg(s.have) : I18n.t("Version not known yet; Update now sorts it out")];
                        if (s.behind === "master")
                            parts.push(I18n.t("master has newer changes"));
                        else if (s.behind)
                            parts.push(I18n.t("%1 is out").arg(s.behind));
                        else if (s.back)
                            parts.push(I18n.t("Update now goes back to %1").arg(s.back));
                        else if (s.latest === "master")
                            parts.push(I18n.t("up to date with master"));
                        else if (s.latest)
                            parts.push(I18n.t("up to date, latest release"));
                        else if (where.fetch && !where.running)
                            parts.push(I18n.t("could not reach GitHub"));
                        if (Number(s.dirty) > 0)
                            parts.push(I18n.t("%1 changed file(s)").arg(Number(s.dirty)));
                        return parts.join(" · ");
                    }
                }
            }

            Action {
                onClicked: card.updatable ? page.updateUmmItOS() : page.look(true)

                visible: card.found
                primary: card.updatable
                icon: page.askingRelease ? "hourglass_top" : card.updatable ? "system_update_alt" : "refresh"
                label: page.askingRelease ? I18n.t("Checking") : card.updatable ? I18n.t("Update now") : I18n.t("Check")
                enabled: !page.askingRelease && !upgrade.running
            }

            Action {
                onClicked: Quickshell.execDetached(["xdg-open", page.source.root])

                visible: card.found
                icon: "folder_open"
                label: I18n.t("Open")
            }
        }
    }

    SettingRow {
        title: I18n.t("Version to follow")
        hint: Settings.channel === "master" ? I18n.t("Every change once it is merged, before it is tested as a release. Things can break. Update now installs it.") : I18n.t("Only finished, tested releases. The installer, the shell and the dotfiles all follow this choice.")
        visible: card.found

        Segmented {
            onPicked: value => {
                Settings.setChannel(value);
                page.look(true);
            }

            anchors.fill: parent
            values: ["release", "master"]
            labels: [I18n.t("Latest release"), "master"]
            current: Settings.channel || "release"
            enabled: !upgrade.running
        }
    }

    SettingsList {
        id: rows

        model: ScriptModel {
            values: page.pending
        }

        delegate: FlyoutRow {
            id: row

            required property string modelData
            readonly property var parts: row.modelData.split(" ")
            readonly property bool aur: row.parts[0] === "aur"

            width: rows.width
            scale: press.pressed ? Theme.pressScale : 1

            Behavior on scale {
                PressAnim {}
            }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: Theme.spacing.medium
                    rightMargin: Theme.spacing.medium
                }

                spacing: Theme.spacing.medium

                MaterialIcon {
                    text: row.hovered ? "open_in_new" : "deployed_code"
                    color: row.hovered ? row.ink : row.inkDim
                    size: Theme.icon.small
                }

                Text {
                    Layout.fillWidth: true
                    text: row.parts[1] ?? ""
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: row.ink
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.smaller
                    font.weight: Theme.weight.medium
                }

                Text {
                    text: (row.parts[2] ?? "") + "  →  " + (row.parts[3] ?? "")
                    textFormat: Text.PlainText
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.small

                    font.features: ({
                            tnum: 1
                        })
                }

                Text {
                    visible: row.aur
                    text: "AUR"
                    color: Theme.accentText
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.small
                    font.weight: Theme.weight.medium
                }
            }

            TapHandler {
                id: press

                onTapped: Quickshell.execDetached(["xdg-open", row.aur ? "https://aur.archlinux.org/packages/" + encodeURIComponent(row.parts[1]) : "https://archlinux.org/packages/?q=" + encodeURIComponent(row.parts[1])])
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            visible: page.status !== "checking" && (page.result === "idle" || page.result === "ok")
            spacing: Theme.spacing.small

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: page.result === "idle" ? "manage_search" : "task_alt"
                color: Theme.dim
                size: Theme.icon.extraLarge
            }

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: page.result === "idle" ? I18n.t("Press Check all to see what an update would bring") : page.behind ? I18n.t("No package updates, but another UmmItOS version is waiting") : page.stale ? I18n.t("Nothing new, but a full upgrade is still worth running") : I18n.t("Nothing to update")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }
        }
    }
}
