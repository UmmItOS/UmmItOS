pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import ".."

Flyout {
    id: root

    required property QsMenuHandle menu

    property var trail: []

    signal done

    onVisibleChanged: {
        if (!visible)
            trail = [];
    }

    implicitWidth: Theme.control.menu
    hug: true
    toggleVisible: false

    QsMenuOpener {
        id: opener

        menu: !root.visible ? null : root.trail.length > 0 ? root.trail[root.trail.length - 1] : root.menu
    }

    Flickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        implicitHeight: rows.implicitHeight
        contentHeight: rows.implicitHeight
        interactive: contentHeight > height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ColumnLayout {
            id: rows

            width: parent.width
            spacing: Theme.spacing.medium

            FlyoutRow {
                Layout.fillWidth: true
                visible: root.trail.length > 0

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: Theme.spacing.medium
                        rightMargin: Theme.spacing.medium
                    }

                    spacing: Theme.spacing.medium

                    MaterialIcon {
                        text: "chevron_left"
                        color: Theme.dim
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Back")
                        color: Theme.dim
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize.normal
                    }
                }

                TapHandler {
                    onTapped: root.trail = root.trail.slice(0, -1)
                }
            }

            Repeater {
                model: opener.children

                Item {
                    id: item

                    required property QsMenuEntry modelData

                    Layout.fillWidth: true
                    implicitHeight: modelData.isSeparator ? Theme.spacing.medium : Theme.control.row

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width - Theme.spacing.medium * 2
                        height: Theme.hairline
                        color: Theme.bgTray
                        visible: item.modelData.isSeparator
                    }

                    FlyoutRow {
                        anchors.fill: parent
                        visible: !item.modelData.isSeparator
                        color: hovered && item.modelData.enabled ? Theme.bgTray : "transparent"

                        RowLayout {
                            anchors {
                                fill: parent
                                leftMargin: Theme.spacing.medium
                                rightMargin: Theme.spacing.medium
                            }

                            spacing: Theme.spacing.medium

                            MaterialIcon {
                                visible: item.modelData.buttonType !== QsMenuButtonType.None

                                text: {
                                    const on = item.modelData.checkState === Qt.Checked;
                                    if (item.modelData.buttonType === QsMenuButtonType.RadioButton)
                                        return on ? "radio_button_checked" : "radio_button_unchecked";
                                    return on ? "check_box" : "check_box_outline_blank";
                                }

                                color: item.modelData.checkState === Qt.Checked ? Theme.accentText : Theme.dim
                                fill: item.modelData.checkState === Qt.Checked ? 1 : 0
                            }

                            IconImage {
                                readonly property var themed: item.modelData.icon.match(/^image:\/\/icon\/([^/].*)$/)

                                visible: item.modelData.buttonType === QsMenuButtonType.None && item.modelData.icon !== "" && status === Image.Ready && (!themed || Quickshell.iconPath(themed[1], true) !== "")
                                implicitSize: Theme.icon.small
                                source: item.modelData.icon
                            }

                            Text {
                                Layout.fillWidth: true
                                textFormat: Text.PlainText
                                text: item.modelData.text.replace(/_([^_])/g, "$1")
                                color: item.modelData.enabled ? Theme.fg : Theme.dim
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize.normal
                                elide: Text.ElideRight
                            }

                            MaterialIcon {
                                visible: item.modelData.hasChildren
                                text: "chevron_right"
                                color: Theme.dim
                            }
                        }

                        TapHandler {
                            onTapped: {
                                if (item.modelData.hasChildren) {
                                    root.trail = root.trail.concat([item.modelData]);
                                } else {
                                    item.modelData.triggered();
                                    root.done();
                                }
                            }

                            enabled: item.modelData.enabled
                        }
                    }
                }
            }
        }
    }
}
