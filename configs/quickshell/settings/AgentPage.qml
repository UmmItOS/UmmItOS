pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import ".."

// Coding agents. Claude Code: what `claude-ds` and `claude-glm` run it with (services/ClaudeProfile.qml).
ColumnLayout {
    id: page

    // The provider whose file the fields below show: "ds" or "glm".
    property string provider: "ds"
    readonly property ClaudeProfile profile: page.provider === "glm" ? glm : deepseek

    spacing: Theme.spacing.large
    Layout.fillHeight: true

    // One value of the config file: Enter saves, and the hint says why when it will not.
    component Field: SettingRow {
        id: field

        required property var names
        property string about: ""
        property bool secret: false
        property string problem: ""
        readonly property string saved: field.secret ? "" : page.profile.values[field.names[0]] ?? ""

        hint: field.problem !== "" ? I18n.t(field.problem) : field.about
        warn: field.problem !== ""
        onSavedChanged: input.text = field.saved

        // What was typed for one provider must not be saved into the other's file.
        Connections {
            target: page

            function onProviderChanged(): void {
                field.problem = "";
                input.text = field.saved;
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.rounding.full
            color: Theme.bgTray

            Text {
                anchors.fill: input
                visible: input.text === ""
                verticalAlignment: Text.AlignVCenter
                textFormat: Text.PlainText
                text: field.secret ? "" : page.profile.defaults[field.names[0]] ?? ""
                elide: Text.ElideRight
                color: Theme.dim
                font: input.font
            }

            TextInput {
                id: input

                function save(): void {
                    field.problem = page.profile.set(field.names, text);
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
        // A hand-made file may set only some of the names; the defaults show only before there is a file.
        readonly property string saved: model.names.map(n => page.profile.values[n]).find(v => v) ?? (page.profile.text === "" ? page.profile.defaults[model.names[0]] : "")

        z: select.open ? 1 : 0

        Select {
            id: select

            onPicked: value => page.profile.set(model.names, value)

            anchors.fill: parent
            values: page.profile.choices(page.profile.models, model.saved)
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
            text: page.profile.failed ? I18n.t("Could not save %1. The fields show what it really holds.").arg(page.profile.file.replace(Settings.home, "~")) : I18n.t("What %1 runs Claude Code with. Press Enter to save a field. Kept in %2, for you only.").arg("claude-" + page.profile.name).arg(page.profile.file.replace(Settings.home, "~"))
            wrapMode: Text.Wrap
            color: page.profile.failed ? Theme.urgent : Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
        }
    }

    SettingRow {
        title: I18n.t("Provider")
        hint: I18n.t("Each has its own key and settings.")

        Segmented {
            onPicked: value => page.provider = value

            anchors.fill: parent
            values: ["ds", "glm"]
            labels: ["DeepSeek", "GLM"]
            current: page.provider
        }
    }

    Field {
        names: ["ANTHROPIC_AUTH_TOKEN"]
        title: I18n.t("API key")
        secret: true
        about: page.profile.tokenSaved ? I18n.t("A key is saved. Paste a new one and press Enter to replace it.") : I18n.t("Paste your key, then press Enter.")
    }

    Action {
        onClicked: page.profile.clearToken()

        Layout.alignment: Qt.AlignRight
        visible: page.profile.tokenSaved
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
            onPicked: value => page.profile.set(["CLAUDE_CODE_EFFORT_LEVEL"], value)

            anchors.fill: parent
            values: ["low", "medium", "high", "max"]
            labels: ["low", "medium", "high", "max"]
            current: page.profile.values.CLAUDE_CODE_EFFORT_LEVEL ?? (page.profile.text === "" ? page.profile.defaults.CLAUDE_CODE_EFFORT_LEVEL : "")
        }
    }

    Field {
        names: ["CLAUDE_CODE_AUTO_COMPACT_WINDOW"]
        title: I18n.t("Compact window")
        about: I18n.t("Tokens in the conversation before Claude Code summarises it.")
    }

    // Fills the page, so a press below the last row still lands here and closes an open list.
    Item {
        Layout.fillHeight: true
    }

    // Names from each service's Claude Code docs; "[1m]" asks for the long context.
    ClaudeProfile {
        id: deepseek

        name: "ds"
        models: ["deepseek-flash[1m]", "deepseek-flash", "deepseek-v4-pro[1m]", "deepseek-v4-pro"]
        defaults: ({
                ANTHROPIC_BASE_URL: "https://api.deepseek.com/anthropic",
                ANTHROPIC_MODEL: "deepseek-flash[1m]",
                ANTHROPIC_DEFAULT_OPUS_MODEL: "deepseek-flash[1m]",
                ANTHROPIC_DEFAULT_SONNET_MODEL: "deepseek-flash[1m]",
                ANTHROPIC_DEFAULT_HAIKU_MODEL: "deepseek-flash",
                CLAUDE_CODE_SUBAGENT_MODEL: "deepseek-flash",
                CLAUDE_CODE_EFFORT_LEVEL: "max",
                CLAUDE_CODE_AUTO_COMPACT_WINDOW: "786432"
            })
    }

    ClaudeProfile {
        id: glm

        name: "glm"
        models: ["glm-5.4[1m]", "glm-5.4", "glm-5.3-flash[1m]", "glm-5.3-flash"]
        defaults: ({
                ANTHROPIC_BASE_URL: "https://api.z.ai/api/anthropic",
                ANTHROPIC_MODEL: "glm-5.4[1m]",
                ANTHROPIC_DEFAULT_OPUS_MODEL: "glm-5.4[1m]",
                ANTHROPIC_DEFAULT_SONNET_MODEL: "glm-5.4[1m]",
                ANTHROPIC_DEFAULT_HAIKU_MODEL: "glm-5.3-flash[1m]",
                CLAUDE_CODE_SUBAGENT_MODEL: "glm-5.3-flash[1m]",
                CLAUDE_CODE_EFFORT_LEVEL: "max",
                CLAUDE_CODE_AUTO_COMPACT_WINDOW: "1000000",
                CLAUDE_CODE_MAX_CONTEXT_TOKENS: "1000000",
                CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC: "1",
                DISABLE_TELEMETRY: "1",
                API_TIMEOUT_MS: "3000000"
            })
    }
}
