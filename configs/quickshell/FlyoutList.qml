import Quickshell
import QtQuick
import QtQuick.Layouts

ListView {
    id: list

    property var values: []
    property bool searching: false
    property string searchText

    property bool atTop: true

    onMovementEnded: atTop = atYBeginning
    onVisibleChanged: atTop = true

    onValuesChanged: {
        if (atTop)
            Qt.callLater(positionViewAtBeginning);
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    clip: true
    spacing: Theme.spacing.extraSmall
    boundsBehavior: Flickable.StopAtBounds

    model: ScriptModel {
        values: list.values
    }

    footer: FlyoutSearching {
        width: list.width
        searching: list.searching
        text: list.searchText
    }
}
