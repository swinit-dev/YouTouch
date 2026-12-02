import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Page {
    id: page
    property var app
    property var py
    property string ytdlpVersion: ""
    property string quickjsVersion: ""
    property string engineError: ""
    property string ytdlpStatus: ""
    property string quickjsStatus: ""
    property string dataStatus: ""
    property bool ytdlpWorking: false
    property bool quickjsWorking: false
    property bool dataBusy: false
    property string pendingImport: ""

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

    function exportData() {
        page.dataBusy = true;
        page.dataStatus = "Preparing your data...";
        page.py.call("backend.export_start", [], function(reply) {});
    }

    function pickImport() {
        var picker = page.app.stack.push(Qt.resolvedUrl("FilePickerPage.qml"), {
            app: page.app,
            title: "Choose a data file",
            kind: "document"
        });
        picker.picked.connect(function(url) {
            page.pendingImport = url;
            confirmImportTimer.start();
        });
    }

    function confirmImport() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/ConfirmDialog.qml"), page, {
            title: "Replace your data?",
            text: "Importing replaces your current local account, likes, dislikes, subscriptions and downloads with the content of the zip file.",
            confirmText: "Import data"
        });
        dialog.confirmed.connect(page.importData);
    }

    function importData() {
        page.dataBusy = true;
        page.dataStatus = "Importing...";
        page.py.call("backend.import_data", [page.pendingImport], function(reply) {
            page.dataBusy = false;
            if (!reply.ok) {
                page.dataStatus = reply.message;
                return;
            }
            page.app.downloadStates = ({});
            page.app.applyProfile(reply.profile);
            page.app.libraryChanged();
            page.app.dataReplaced();
            page.dataStatus = "Data imported.";
        });
    }

    function confirmReset() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/ConfirmDialog.qml"), page, {
            title: "Are you sure?",
            text: "This permanently deletes your local account, likes, dislikes, subscriptions and downloaded videos from this device. This cannot be undone.",
            confirmText: "Delete everything"
        });
        dialog.confirmed.connect(page.resetData);
    }

    function resetData() {
        page.dataBusy = true;
        page.py.call("backend.reset_data", [], function(profile) {
            page.dataBusy = false;
            page.app.downloadStates = ({});
            page.app.applyProfile(profile);
            page.app.libraryChanged();
            page.app.dataReplaced();
            page.app.stack.pop();
            page.app.openProfile(true);
        });
    }

    Timer {
        id: confirmImportTimer
        interval: 400
        onTriggered: page.confirmImport()
    }

    Connections {
        target: page.app
        onExportFinished: {
            page.dataBusy = false;
            if (!ok) {
                page.dataStatus = value;
                return;
            }
            page.dataStatus = "Choose where to save the file.";
            page.app.stack.push(Qt.resolvedUrl("ExportPage.qml"), {app: page.app, fileUrl: "file://" + value});
        }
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

            Label {
                text: "Data"
                textSize: Label.Large
            }

            Label {
                width: parent.width
                text: "Your local account, likes, dislikes, subscriptions and downloads."
                wrapMode: Text.WordWrap
                textSize: Label.Small
                color: theme.palette.normal.backgroundSecondaryText
            }

            Button {
                text: "Export data"
                enabled: !page.dataBusy
                onClicked: page.exportData()
            }

            Button {
                text: "Import data"
                enabled: !page.dataBusy
                onClicked: page.pickImport()
            }

            Button {
                text: "Reset data"
                color: theme.palette.normal.negative
                enabled: !page.dataBusy
                onClicked: page.confirmReset()
            }

            ActivityIndicator {
                running: page.dataBusy
            }

            Label {
                width: parent.width
                visible: page.dataStatus !== ""
                text: page.dataStatus
                wrapMode: Text.WordWrap
            }

            ListItem {
                width: parent.width
                height: units.gu(7)
                onClicked: page.app.openInfo()

                ListItemLayout {
                    title.text: "Info"

                    Icon {
                        SlotsLayout.position: SlotsLayout.Leading
                        width: units.gu(3)
                        height: width
                        name: "info"
                        color: theme.palette.normal.baseText
                    }

                    ProgressionSlot {}
                }
            }
        }
    }
}
