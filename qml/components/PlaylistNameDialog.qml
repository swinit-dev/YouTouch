import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property string initial: ""
    property string confirmText: "Create"
    signal named(string name)

    title: "Playlist name"

    function submit() {
        if (field.text.trim() === "") {
            return;
        }
        dialog.named(field.text.trim());
        PopupUtils.close(dialog);
    }

    TextField {
        id: field
        text: dialog.initial
        placeholderText: "Name"
        inputMethodHints: Qt.ImhNoPredictiveText
        onAccepted: dialog.submit()
        Component.onCompleted: forceActiveFocus()
    }

    Button {
        text: dialog.confirmText
        color: theme.palette.normal.positive
        enabled: field.text.trim() !== ""
        onClicked: dialog.submit()
    }

    Button {
        text: "Cancel"
        onClicked: PopupUtils.close(dialog)
    }
}
