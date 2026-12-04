import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property string videoLabel: "Video"
    signal chosen(string kind)

    title: "Download"
    text: "Choose what to save on this device."

    Button {
        text: dialog.videoLabel
        iconName: "camera-video"
        color: theme.palette.normal.positive
        onClicked: {
            dialog.chosen("video");
            PopupUtils.close(dialog);
        }
    }

    Button {
        text: "Audio"
        iconName: "audio-speakers-symbolic"
        onClicked: {
            dialog.chosen("audio");
            PopupUtils.close(dialog);
        }
    }

    Button {
        text: "Cancel"
        onClicked: PopupUtils.close(dialog)
    }
}
