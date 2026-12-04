import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    signal copyRequested()
    signal shareRequested()

    title: "Share"
    text: "Share the link to this video."

    Button {
        text: "Copy link"
        iconName: "edit-copy"
        onClicked: {
            dialog.copyRequested();
            PopupUtils.close(dialog);
        }
    }

    Button {
        text: "Share with..."
        iconName: "share"
        color: theme.palette.normal.positive
        onClicked: {
            dialog.shareRequested();
            PopupUtils.close(dialog);
        }
    }

    Button {
        text: "Cancel"
        onClicked: PopupUtils.close(dialog)
    }
}
