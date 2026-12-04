pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

// Coding agents. Claude Code: what `claude-ds` runs it with (services/ClaudeDs.qml).
ColumnLayout {
    id: page

    spacing: Theme.spacing.large

    // One value of the config file: Enter saves, and the hint says why when it will not.
    component Field: SettingRow {
        id: field

        required property var names
        property string about: ""
        property bool secret: false
        property string problem: ""
        readonly property string saved: field.secret ? "" : ClaudeDs.values[field.names[0]] ?? ""

        hint: field.problem !== "" ? I18n.t(field.problem) : field.about
        warn: field.problem !== ""
        onSavedChanged: input.text = field.saved

        Rectangle {
            anchors.fill: parent
            radius: Theme.rounding.full
            color: Theme.bgTray

            Text {
                anchors.fill: input
                visible: input.text === ""
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                text: field.secret ? "" : ClaudeDs.defaults[field.names[0]] ?? ""
                elide: Text.ElideRight
                color: Theme.dim
                font: input.font
            }

            TextInput {
                id: input

                function save(): void {
                    field.problem = ClaudeDs.set(field.names, text);
                    if (field.problem === "" && field.secret)
                        text = "";
                }

                Component.onCompleted: text = field.saved
                Keys.onReturnPressed: save()
                Keys.onEnterPressed: save()
                onTextEdited: field.problem = ""

                anchors {
                    fill: parent
                    leftMargin: Theme.spacing.large
                    rightMargin: Theme.spacing.large
                }

                verticalAlignment: TextInput.AlignVCenter
                echoMode: field.secret ? TextInput.Password : TextInput.Normal
                color: Theme.fg
                selectByMouse: true
                clip: true
                activeFocusOnTab: true
                Accessible.name: field.title
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }
        }
    }

    // A model setting, chosen from a list; raised while open so the list covers the rows below.
    component ModelRow: SettingRow {
        id: model

        required property var names
        readonly property string saved: ClaudeDs.values[model.names[0]] ?? ClaudeDs.defaults[model.names[0]]

        z: select.open ? 1 : 0

        Select {
            id: select

            onPicked: value => ClaudeDs.set(model.names, value)

            anchors.fill: parent
            values: ClaudeDs.choices(ClaudeDs.models, model.saved)
            current: model.saved
            label: model.title
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Text {
            text: I18n.t("Agent")
            color: Theme.fg
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.fontSize.larger
            font.weight: Theme.weight.bold
        }

        Text {
            Layout.fillWidth: true
            text: I18n.t("Coding agents you run in a terminal.")
            wrapMode: Text.Wrap
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Text {
            text: "Claude Code"
            color: Theme.accentText
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.normal
            font.weight: Theme.weight.bold
        }

        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: I18n.t("What claude-ds runs Claude Code with. Press Enter to save a field. Kept in %1, for you only.").arg(ClaudeDs.file.replace(Settings.home, "~"))
            wrapMode: Text.Wrap
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
        }
    }

    Field {
        names: ["ANTHROPIC_AUTH_TOKEN"]
        title: I18n.t("API key")
        secret: true
        about: ClaudeDs.tokenSaved ? I18n.t("A key is saved. Paste a new one and press Enter to replace it.") : I18n.t("Paste your key, then press Enter.")
    }

    Action {
        onClicked: ClaudeDs.clearToken()

        Layout.alignment: Qt.AlignRight
        visible: ClaudeDs.tokenSaved
        icon: "delete"
        label: I18n.t("Remove the key")
    }

    Field {
        names: ["ANTHROPIC_BASE_URL"]
        title: I18n.t("API address")
        about: I18n.t("An address that speaks the Anthropic API. Your key is sent there.")
    }

    ModelRow {
        names: ["ANTHROPIC_MODEL", "ANTHROPIC_DEFAULT_OPUS_MODEL", "ANTHROPIC_DEFAULT_SONNET_MODEL"]
        title: I18n.t("Model")
        hint: I18n.t("Used as the main, Opus and Sonnet model.")
    }

    ModelRow {
        names: ["ANTHROPIC_DEFAULT_HAIKU_MODEL", "CLAUDE_CODE_SUBAGENT_MODEL"]
        title: I18n.t("Small model")
        hint: I18n.t("Used as the Haiku model and for subagents.")
    }

    SettingRow {
        title: I18n.t("Effort")
        hint: I18n.t("How hard the model thinks before it answers.")

        Segmented {
            onPicked: value => ClaudeDs.set(["CLAUDE_CODE_EFFORT_LEVEL"], value)

            anchors.fill: parent
            values: ["low", "medium", "high", "max"]
            labels: ["low", "medium", "high", "max"]
            current: ClaudeDs.values.CLAUDE_CODE_EFFORT_LEVEL ?? ClaudeDs.defaults.CLAUDE_CODE_EFFORT_LEVEL
        }
    }

    Field {
        names: ["CLAUDE_CODE_AUTO_COMPACT_WINDOW"]
        title: I18n.t("Compact window")
        about: I18n.t("Tokens in the conversation before Claude Code summarises it.")
    }
}
