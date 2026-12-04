import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property var qualityLabels: []
    property int qualityIndex: 0
    property bool localMedia: false
    property var speedLabels: ["0.5x", "0.75x", "1x", "1.25x", "1.5x", "2x"]
    property int speedIndex: 2
    property bool speedLocked: false
    property bool repeat: false
    signal qualityChosen(int index)
    signal speedChosen(int index)
    signal repeatChosen(bool value)

    title: "Player settings"

    OptionSelector {
        text: "Quality"
        enabled: !dialog.localMedia
        model: dialog.localMedia ? ["Local media"] : dialog.qualityLabels
        selectedIndex: dialog.localMedia ? 0 : dialog.qualityIndex
        onSelectedIndexChanged: {
            if (!dialog.localMedia && selectedIndex !== dialog.qualityIndex) {
                dialog.qualityIndex = selectedIndex;
                dialog.qualityChosen(selectedIndex);
            }
        }
    }

    OptionSelector {
        text: dialog.speedLocked ? "Playback speed (not supported on this system)" : "Playback speed"
        enabled: !dialog.speedLocked
        model: dialog.speedLabels
        selectedIndex: dialog.speedIndex
        onSelectedIndexChanged: {
            if (selectedIndex !== dialog.speedIndex) {
                dialog.speedIndex = selectedIndex;
                dialog.speedChosen(selectedIndex);
            }
        }
    }

    Item {
        width: parent.width
        height: units.gu(5)

        Label {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            text: "Repeat"
        }

        Switch {
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            checked: dialog.repeat
            onClicked: {
                dialog.repeat = checked;
                dialog.repeatChosen(checked);
            }
        }
    }

    Button {
        text: "Close"
        onClicked: PopupUtils.close(dialog)
    }
}
