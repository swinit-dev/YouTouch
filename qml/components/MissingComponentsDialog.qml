import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property var py
    property var missing: []
    property bool working: false
    property string errorText: ""

    title: "Missing components!"
    text: "For this app to work, you need " + dialog.names() + "."

    function names() {
        return dialog.missing.map(function(name) {
            return "'" + name + "'";
        }).join(" and ");
    }

    function download() {
        dialog.working = true;
        dialog.errorText = "";
        dialog.py.call("backend.install_missing", [], function(reply) {
            dialog.working = false;
            if (reply.ok) {
                PopupUtils.close(dialog);
            } else {
                dialog.errorText = reply.message;
            }
        });
    }

    ActivityIndicator {
        visible: dialog.working
        running: dialog.working
    }

    Label {
        width: parent.width
        visible: dialog.working
        text: "Downloading..."
        horizontalAlignment: Text.AlignHCenter
    }

    Label {
        width: parent.width
        visible: dialog.errorText !== ""
        text: dialog.errorText
        wrapMode: Text.WordWrap
        color: theme.palette.normal.negative
    }

    Button {
        text: "Download components"
        color: theme.palette.normal.positive
        enabled: !dialog.working
        onClicked: dialog.download()
    }

    Button {
        text: "Not now"
        enabled: !dialog.working
        onClicked: PopupUtils.close(dialog)
    }
}
