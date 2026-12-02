import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property var qualityLabels: []
    property int qualityIndex: 0
    property var speedLabels: ["0.5x", "0.75x", "1x", "1.25x", "1.5x", "2x"]
    property int speedIndex: 2
    signal qualityChosen(int index)
    signal speedChosen(int index)

    title: "Player settings"

    OptionSelector {
        text: "Quality"
        model: dialog.qualityLabels
        selectedIndex: dialog.qualityIndex
        onSelectedIndexChanged: {
            if (selectedIndex !== dialog.qualityIndex) {
                dialog.qualityIndex = selectedIndex;
                dialog.qualityChosen(selectedIndex);
            }
        }
    }

    OptionSelector {
        text: "Playback speed"
        model: dialog.speedLabels
        selectedIndex: dialog.speedIndex
        onSelectedIndexChanged: {
            if (selectedIndex !== dialog.speedIndex) {
                dialog.speedIndex = selectedIndex;
                dialog.speedChosen(selectedIndex);
            }
        }
    }

    Button {
        text: "Close"
        onClicked: PopupUtils.close(dialog)
    }
}
