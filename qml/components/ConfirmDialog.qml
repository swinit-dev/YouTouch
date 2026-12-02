import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property string confirmText: "Confirm"
    property bool destructive: true
    signal confirmed()

    Button {
        text: dialog.confirmText
        color: dialog.destructive ? theme.palette.normal.negative : theme.palette.normal.positive
        onClicked: {
            dialog.confirmed();
            PopupUtils.close(dialog);
        }
    }

    Button {
        text: "Cancel"
        onClicked: PopupUtils.close(dialog)
    }
}
