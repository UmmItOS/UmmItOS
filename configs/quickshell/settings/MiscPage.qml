import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: page

    property bool keyRejected: false

    spacing: Theme.spacing.large

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Text {
            text: I18n.t("Misc")
            color: Theme.fg
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.fontSize.larger
            font.weight: Theme.weight.bold
        }

        Text {
            Layout.fillWidth: true
            text: I18n.t("Small things that have no page of their own.")
            wrapMode: Text.Wrap
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
        }
    }

    SettingRow {
        title: I18n.t("Activate Linux")
        hint: I18n.t("A grey reminder in the corner of the screen, as another system has.")

        Toggle {
            onToggled: Settings.setActivate(!Settings.activateShow)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.activateShow
        }
    }

    SettingRow {
        title: I18n.t("Show FPS")
        hint: I18n.t("A frame-rate counter in the top-left corner, like cl_showfps 1.")

        Toggle {
            onToggled: Settings.setFps(!Settings.fpsShow)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.fpsShow
        }
    }

    SettingRow {
        title: I18n.t("One window per workspace")
        hint: Settings.rulesReady ? I18n.t("Every new window opens on a workspace of its own. Off, a workspace keeps at most two tiled windows.") : I18n.t("Your Hyprland rules are older, so this does nothing yet. See DOCS/MEETINGS.md, Updating an existing install.")
        warn: !Settings.rulesReady

        Toggle {
            onToggled: Settings.setPerWorkspace(!Settings.perWorkspace)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.perWorkspace
        }
    }

    SettingRow {
        title: I18n.t("Warn about heavy processes")
        hint: I18n.t("When one process keeps the CPU above %1% or the GPU above %2% for %3 seconds, the bar says so. It never kills anything.").arg(Theme.hog.cpu).arg(Theme.hog.gpu).arg(Theme.hog.samples * Theme.duration.hogPoll / 1000)

        Toggle {
            onToggled: Settings.setHogWarn(!Settings.hogWarn)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.hogWarn
        }
    }

    SettingRow {
        title: I18n.t("Mask mode")
        hint: I18n.t("Hides your Wi-Fi name, user name, computer name and weather place in the bar, notices, lock screen, SAO menu, Settings and weather card, for a screenshot or a screen share.")

        Toggle {
            onToggled: Settings.setMask(!Settings.mask)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.mask
        }
    }

    SettingRow {
        title: I18n.t("Power saving")
        hint: I18n.t("Below this battery level and not charging: no animations, no frame counter, no audio spectrum, no blur. They come back 5 points higher, or when you plug in.")

        Segmented {
            onPicked: value => Settings.setPowerSave(value)

            anchors.fill: parent
            values: [0, 20, 30, 40]
            labels: [I18n.t("Off"), "20%", "30%", "40%"]
            current: Settings.powerSaveBelow
        }
    }

    SettingRow {
        title: I18n.t("Power saving when hot")
        hint: I18n.t("The same, when the CPU or the graphics chip gets this hot. It also stops the frame counter and the audio spectrum and switches the blur off, and they come back 10 degrees lower.")

        Segmented {
            onPicked: value => Settings.setPowerSaveHot(value)

            anchors.fill: parent
            values: [0, 50, 60, 70, 85]
            labels: [I18n.t("Off"), "50°", "60°", "70°", "85°"]
            current: Settings.powerSaveHot
        }
    }

    SettingRow {
        title: I18n.t("Claude Code usage")
        hint: ClaudeUsage.detected && !ClaudeUsage.available ? I18n.t("You don't have Claude Code.") : ClaudeUsage.problem !== "" ? I18n.t(ClaudeUsage.problem) : I18n.t("A desktop card with your 5-hour and weekly limits. It adds a status line to Claude Code and makes no requests of its own.")

        Toggle {
            onToggled: Settings.setClaudeCard(!Settings.claudeShow)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.claudeShow
        }
    }

    SettingRow {
        title: I18n.t("Antigravity usage")
        hint: AgyUsage.detected && !AgyUsage.available ? I18n.t("You don't have Antigravity.") : I18n.t("A desktop card with your Antigravity limits. It runs agy usage every 5 minutes, which asks Google.")

        Toggle {
            onToggled: Settings.setAgyCard(!Settings.agyShow)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.agyShow
        }
    }

    SettingRow {
        title: I18n.t("DeepSeek balance")
        hint: I18n.t("A card on the desktop with what is left on your DeepSeek account. It needs the key below.")

        Toggle {
            onToggled: Settings.setDeepseekCard(!Settings.deepseekShow)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.deepseekShow
        }
    }

    SettingRow {
        title: I18n.t("DeepSeek API key")
        hint: page.keyRejected ? I18n.t("That does not look like a key.") : DeepSeek.keySaved ? I18n.t("A key is saved. Paste a new one and press Enter to replace it.") : I18n.t("Paste your key, then press Enter. It stays in ~/.config/ummitos/deepseek.key, for you only.")
        warn: page.keyRejected

        Rectangle {
            anchors.fill: parent
            radius: Theme.rounding.full
            color: Theme.bgTray

            TextInput {
                id: keyField

                function save(): void {
                    page.keyRejected = !DeepSeek.setKey(text);
                    if (!page.keyRejected)
                        text = "";
                }

                Keys.onReturnPressed: save()
                Keys.onEnterPressed: save()
                onTextEdited: page.keyRejected = false

                anchors {
                    fill: parent
                    leftMargin: Theme.spacing.large
                    rightMargin: Theme.spacing.large
                }

                verticalAlignment: TextInput.AlignVCenter
                echoMode: TextInput.Password
                color: Theme.fg
                selectByMouse: true
                clip: true
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: DeepSeek.keySaved

        Item {
            Layout.fillWidth: true
        }

        Action {
            onClicked: DeepSeek.clearKey()

            icon: "delete"
            label: I18n.t("Remove the key")
        }
    }

    SettingRow {
        title: I18n.t("Read the balance every")
        hint: I18n.t("How often the card asks DeepSeek again while it shows.")

        Segmented {
            onPicked: value => Settings.setDeepseekSeconds(value)

            anchors.fill: parent
            values: [15, 30, 60, 300, 600]
            labels: [I18n.t("%1 s").arg(15), I18n.t("%1 s").arg(30), I18n.t("%1 min").arg(1), I18n.t("%1 min").arg(5), I18n.t("%1 min").arg(10)]
            current: Settings.deepseekSeconds
        }
    }

    SettingRow {
        title: I18n.t("Balance currency")
        hint: I18n.t("DeepSeek reports each currency the account holds. This picks which one the card shows; nothing is converted.")

        Segmented {
            onPicked: value => Settings.setDeepseekCurrency(value)

            anchors.fill: parent
            values: ["CNY", "USD"]
            labels: ["CNY ¥", "USD $"]
            current: Settings.deepseekCurrency
        }
    }

    Item {
        Layout.fillHeight: true
    }
}
