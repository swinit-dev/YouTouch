import QtQuick 2.12
import Lomiri.Components 1.3

Page {
    id: page
    property var py
    property string engineVersion: ""
    property string engineError: ""
    property string statusText: ""
    property bool working: false

    header: PageHeader {
        id: header
        title: "Settings"
    }

    Component.onCompleted: page.py.call("backend.engine_info", [], function(info) {
        page.engineVersion = info.version;
        page.engineError = info.error;
    })

    function updateEngine() {
        page.working = true;
        page.statusText = "Checking for updates...";
        page.py.call("backend.update_engine", [], function(reply) {
            page.working = false;
            if (reply.status === "updated") {
                page.engineVersion = reply.version;
                page.engineError = "";
                page.statusText = "Updated to " + reply.version;
            } else if (reply.status === "up_to_date") {
                page.statusText = "Already up to date";
            } else {
                page.statusText = reply.message;
            }
        });
    }

    Column {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            margins: units.gu(2)
        }
        spacing: units.gu(2)

        Label {
            text: "yt-dlp engine"
            textSize: Label.Large
        }

        Label {
            width: parent.width
            text: page.engineVersion !== "" ? "Installed version: " + page.engineVersion : "Engine not available"
            wrapMode: Text.WordWrap
        }

        Label {
            width: parent.width
            visible: page.engineError !== ""
            text: "Last load error: " + page.engineError
            wrapMode: Text.WordWrap
            color: theme.palette.normal.negative
        }

        Button {
            text: "Update yt-dlp"
            color: theme.palette.normal.positive
            enabled: !page.working
            onClicked: page.updateEngine()
        }

        ActivityIndicator {
            running: page.working
        }

        Label {
            width: parent.width
            visible: page.statusText !== ""
            text: page.statusText
            wrapMode: Text.WordWrap
        }
    }
}
