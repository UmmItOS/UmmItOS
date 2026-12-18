pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Layouts
import ".."

ColumnLayout {
    id: page

    property string problem: ""
    property var editing: null

    function add(): void {
        page.problem = page.editing ? Countdown.edit(page.editing.at, page.editing.title, nameField.text, whenField.text, venueField.text) : Countdown.add(nameField.text, whenField.text, venueField.text);
        if (page.problem === "")
            page.clear();
    }

    function clear(): void {
        page.editing = null;
        nameField.text = "";
        whenField.text = "";
        venueField.text = "";
        page.problem = "";
    }

    function change(item: var): void {
        page.editing = item;
        nameField.text = item.title;
        whenField.text = Countdown.input(item.at);
        venueField.text = item.venue ?? "";
        page.problem = "";
        nameField.forceActiveFocus();
    }

    spacing: Theme.spacing.large

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Text {
            text: I18n.t("Countdown")
            color: Theme.fg
            font.family: Theme.fontDisplay
            font.pixelSize: Theme.fontSize.larger
            font.weight: Theme.weight.bold
        }

        Text {
            Layout.fillWidth: true
            text: I18n.t("Exams and deadlines you are counting down to.")
            wrapMode: Text.Wrap
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
        }
    }

    SettingRow {
        title: I18n.t("Show on desktop")
        hint: I18n.t("A card with the next one coming up.")

        Toggle {
            onToggled: Settings.setCountdownCard(!Settings.countdownShow)

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: Settings.countdownShow
        }
    }

    SettingRow {
        title: I18n.t("Name")
        hint: I18n.t("What you are counting down to, such as an exam or a deadline.")

        Rectangle {
            anchors.fill: parent
            radius: Theme.rounding.full
            color: Theme.bgTray

            TextInput {
                id: nameField

                Keys.onReturnPressed: page.add()
                Keys.onEnterPressed: page.add()
                onTextEdited: page.problem = ""

                anchors {
                    fill: parent
                    leftMargin: Theme.spacing.large
                    rightMargin: Theme.spacing.large
                }

                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg
                selectByMouse: true
                clip: true
                maximumLength: Theme.countdown.titleMax
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }
        }
    }

    SettingRow {
        title: I18n.t("Date and time")
        hint: I18n.t("Your local time, written YYYY-MM-DD HH:MM.")

        Rectangle {
            anchors.fill: parent
            radius: Theme.rounding.full
            color: Theme.bgTray

            TextInput {
                id: whenField

                Keys.onReturnPressed: page.add()
                Keys.onEnterPressed: page.add()
                onTextEdited: page.problem = ""

                anchors {
                    fill: parent
                    leftMargin: Theme.spacing.large
                    rightMargin: Theme.spacing.large
                }

                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg
                selectByMouse: true
                clip: true
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    visible: whenField.text === ""
                    text: "YYYY-MM-DD HH:MM"
                    color: Theme.dim
                    font: whenField.font
                }
            }
        }
    }

    SettingRow {
        title: I18n.t("Venue")
        hint: I18n.t("Where it is, such as a hall or a room. Optional.")

        Rectangle {
            anchors.fill: parent
            radius: Theme.rounding.full
            color: Theme.bgTray

            TextInput {
                id: venueField

                Keys.onReturnPressed: page.add()
                Keys.onEnterPressed: page.add()
                onTextEdited: page.problem = ""

                anchors {
                    fill: parent
                    leftMargin: Theme.spacing.large
                    rightMargin: Theme.spacing.large
                }

                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg
                selectByMouse: true
                clip: true
                maximumLength: Theme.countdown.titleMax
                font.family: Theme.font
                font.pixelSize: Theme.fontSize.smaller
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Theme.spacing.large

        Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: page.problem === "" ? "" : I18n.t(page.problem)
            wrapMode: Text.Wrap
            color: Theme.warn
            font.family: Theme.font
            font.pixelSize: Theme.fontSize.small
        }

        Action {
            onClicked: page.problem = Countdown.exportIcs()

            icon: "download"
            label: I18n.t("Export")
        }

        Action {
            onClicked: page.problem = Countdown.importIcs()

            icon: "upload"
            label: I18n.t("Import")
        }

        Action {
            onClicked: page.clear()

            visible: page.editing !== null
            icon: "close"
            label: I18n.t("Cancel")
        }

        Action {
            onClicked: page.add()

            primary: true
            icon: page.editing ? "check" : "add"
            label: page.editing ? I18n.t("Save") : I18n.t("Add")
        }
    }

    Text {
        Layout.fillWidth: true
        visible: Countdown.upcoming.length === 0
        horizontalAlignment: Text.AlignHCenter
        text: I18n.t("Nothing coming up yet.")
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: Theme.fontSize.normal
    }

    SettingsList {
        id: list

        spacing: Theme.spacing.small
        model: ScriptModel {
            values: Countdown.upcoming
        }

        delegate: Rectangle {
            id: card

            required property var modelData

            width: list.width
            implicitHeight: line.implicitHeight + Theme.spacing.large * 2
            radius: Theme.rounding.large
            color: Theme.glass

            RowLayout {
                id: line

                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: Theme.spacing.large
                    rightMargin: Theme.spacing.large
                }

                spacing: Theme.spacing.large

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: card.modelData?.title ?? ""
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize.normal
                        font.weight: Theme.weight.medium
                    }

                    Text {
                        Layout.fillWidth: true
                        textFormat: Text.PlainText
                        text: Countdown.stamp(card.modelData?.at ?? 0) + ((card.modelData?.venue ?? "") !== "" ? " · " + card.modelData.venue : "")
                        elide: Text.ElideRight
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize.small
                    }
                }

                Text {
                    textFormat: Text.PlainText
                    text: I18n.t("%1 left").arg(Countdown.format((card.modelData?.at ?? 0) - Countdown.now / 1000))
                    color: Theme.accentText
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize.small

                    font.features: ({
                            tnum: 1
                        })
                }

                Action {
                    onClicked: page.change(card.modelData)

                    icon: "edit"
                    label: I18n.t("Edit")
                }

                Action {
                    onClicked: Countdown.remove(card.modelData.at, card.modelData.title)

                    icon: "delete"
                    label: I18n.t("Remove")
                }
            }
        }
    }
}
