import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property var app
    // verify, create, change or remove
    property string mode: "verify"
    property bool busy: false
    signal accepted()

    readonly property bool needsCurrent: dialog.mode !== "create"
    readonly property bool needsNew: dialog.mode === "create" || dialog.mode === "change"

    title: {
        if (dialog.mode === "verify") {
            return "Settings locked";
        }
        if (dialog.mode === "create") {
            return "Set a password";
        }
        return dialog.mode === "change" ? "Change password" : "Remove password";
    }
    text: dialog.mode === "verify" ? "Enter the password to open the settings." : ""

    function submit() {
        if (dialog.busy) {
            return;
        }
        errorLabel.text = "";
        if (dialog.needsNew) {
            if (fresh.text.length < 4) {
                errorLabel.text = "Use at least 4 characters.";
                return;
            }
            if (fresh.text !== again.text) {
                errorLabel.text = "The passwords do not match.";
                return;
            }
        }
        var method = "lock_verify";
        var args = [current.text];
        if (dialog.mode === "create") {
            method = "lock_set";
            args = ["", fresh.text];
        } else if (dialog.mode === "change") {
            method = "lock_set";
            args = [current.text, fresh.text];
        } else if (dialog.mode === "remove") {
            method = "lock_clear";
        }
        dialog.busy = true;
        dialog.app.request(method, args, function(reply) {
            dialog.busy = false;
            if (!reply.ok) {
                errorLabel.text = reply.error || "Wrong password.";
                return;
            }
            dialog.accepted();
            PopupUtils.close(dialog);
        });
    }

    TextField {
        id: current
        visible: dialog.needsCurrent
        placeholderText: dialog.mode === "verify" ? "Password" : "Current password"
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        onAccepted: dialog.submit()
    }

    TextField {
        id: fresh
        visible: dialog.needsNew
        placeholderText: "New password"
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
    }

    TextField {
        id: again
        visible: dialog.needsNew
        placeholderText: "Repeat the new password"
        echoMode: TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        onAccepted: dialog.submit()
    }

    Label {
        id: errorLabel
        visible: text !== ""
        wrapMode: Text.WordWrap
        color: theme.palette.normal.negative
    }

    Button {
        text: "OK"
        color: theme.palette.normal.positive
        enabled: !dialog.busy
        onClicked: dialog.submit()
    }

    Button {
        text: "Cancel"
        onClicked: PopupUtils.close(dialog)
    }

    Component.onCompleted: (dialog.needsCurrent ? current : fresh).forceActiveFocus()
}
