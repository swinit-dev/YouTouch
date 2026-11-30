import QtQuick 2.12
import Lomiri.Components 1.3

Page {
    id: page
    property var py
    property string ytdlpVersion: ""
    property string quickjsVersion: ""
    property string engineError: ""
    property string ytdlpStatus: ""
    property string quickjsStatus: ""
    property bool ytdlpWorking: false
    property bool quickjsWorking: false

    header: PageHeader {
        id: header
        title: "Settings"
    }

    Component.onCompleted: page.py.call("backend.components_info", [], function(info) {
        page.ytdlpVersion = info.ytdlp;
        page.quickjsVersion = info.quickjs;
        page.engineError = info.error;
    })

    function upgrade(method, workingProperty, statusProperty, versionProperty, name) {
        page[workingProperty] = true;
        page[statusProperty] = "Checking for updates...";
        page.py.call(method, [], function(reply) {
            page[workingProperty] = false;
            if (reply.status === "updated") {
                page[versionProperty] = reply.version;
                page[statusProperty] = name + " updated to " + reply.version;
                if (name === "yt-dlp") {
                    page.engineError = "";
                }
            } else if (reply.status === "up_to_date") {
                page[statusProperty] = name + " is already up to date";
            } else {
                page[statusProperty] = reply.message;
            }
        });
    }

    Flickable {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        contentHeight: column.height + units.gu(4)
        clip: true

        Column {
            id: column
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: units.gu(2)
            }
            spacing: units.gu(2)

            Label {
                text: "yt-dlp"
                textSize: Label.Large
            }

            Label {
                width: parent.width
                text: page.ytdlpVersion !== "" ? "Installed version: " + page.ytdlpVersion : "Not installed"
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
                text: "Upgrade yt-dlp"
                color: theme.palette.normal.positive
                enabled: !page.ytdlpWorking && !page.quickjsWorking
                onClicked: page.upgrade("backend.update_engine", "ytdlpWorking", "ytdlpStatus", "ytdlpVersion", "yt-dlp")
            }

            ActivityIndicator {
                running: page.ytdlpWorking
            }

            Label {
                width: parent.width
                visible: page.ytdlpStatus !== ""
                text: page.ytdlpStatus
                wrapMode: Text.WordWrap
            }

            Label {
                text: "QuickJS-NG"
                textSize: Label.Large
            }

            Label {
                width: parent.width
                text: page.quickjsVersion !== "" ? "Installed version: " + page.quickjsVersion : "Not installed"
                wrapMode: Text.WordWrap
            }

            Button {
                text: "Upgrade QuickJS-NG"
                color: theme.palette.normal.positive
                enabled: !page.ytdlpWorking && !page.quickjsWorking
                onClicked: page.upgrade("backend.update_quickjs", "quickjsWorking", "quickjsStatus", "quickjsVersion", "QuickJS-NG")
            }

            ActivityIndicator {
                running: page.quickjsWorking
            }

            Label {
                width: parent.width
                visible: page.quickjsStatus !== ""
                text: page.quickjsStatus
                wrapMode: Text.WordWrap
            }
        }
    }
}
