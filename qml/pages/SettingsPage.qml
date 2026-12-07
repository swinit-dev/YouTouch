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
    readonly property var architectures: [
        {id: "arm64", label: "ARM64"},
        {id: "amd64", label: "AMD64"},
        {id: "armhf", label: "ARMHF"}
    ]
    readonly property var ytdlpChannels: [
        {id: "stable", label: "Stable"},
        {id: "nightly", label: "Nightly"},
        {id: "master", label: "Master"}
    ]
    property var quickjsReleases: [{id: "latest", label: "Latest release"}]
    property bool releasesReady: false
    property var qualityHeights: [0, 144, 240, 360, 480, 720, 1080]
    property var qualityLabels: ["Auto", "144p", "240p", "360p", "480p", "720p", "1080p"]

    header: PageHeader {
        id: header
        title: "Settings"
        trailingActionBar.actions: [
            Action {
                iconName: "info"
                text: "About"
                onTriggered: page.app.openInfo()
            }
        ]
    }

    function indexOfId(list, id, fallback) {
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === id) {
                return i;
            }
        }
        return fallback;
    }

    function labelsOf(list) {
        return list.map(function(entry) {
            return entry.label;
        });
    }

    function selectedArch() {
        return page.app.effectiveArch;
    }

    Component.onCompleted: {
        page.py.call("backend.components_info", [], function(info) {
            page.ytdlpVersion = info.ytdlp;
            page.quickjsVersion = info.quickjs;
            page.engineError = info.error;
        });
        page.py.call("backend.quickjs_releases", [], function(reply) {
            var releases = reply.releases;
            if (page.indexOfId(releases, page.app.quickjsRelease, -1) < 0) {
                releases = releases.concat([{id: page.app.quickjsRelease, label: page.app.quickjsRelease}]);
            }
            page.quickjsReleases = releases;
            page.releasesReady = true;
        });
    }

    function upgrade(method, args, workingProperty, statusProperty, versionProperty, name) {
        page[workingProperty] = true;
        page[statusProperty] = "Checking for updates...";
        page.py.call(method, args, function(reply) {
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

    function confirmRemove(method, versionProperty, statusProperty, name) {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/ConfirmDialog.qml"), page, {
            title: "Remove " + name + "?",
            text: name + " will be deleted from this device. Videos will not play until it is installed again.",
            confirmText: "Remove"
        });
        dialog.confirmed.connect(function() {
            page.py.call(method, [], function(reply) {
                page[versionProperty] = "";
                page[statusProperty] = name + " removed";
                if (name === "yt-dlp") {
                    page.engineError = "";
                }
            });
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
            text: "Importing replaces your current local account, likes, dislikes, subscriptions, history, playlists and downloads with the content of the zip file.",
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
            text: "This permanently deletes your local account, likes, dislikes, subscriptions, history, playlists and downloaded videos from this device. This cannot be undone.",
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
                horizontalCenter: parent.horizontalCenter
                margins: units.gu(2)
            }
            width: Math.min(page.width - units.gu(4), units.gu(70))
            spacing: units.gu(2)

            Label {
                text: "Playback"
                textSize: Label.Large
            }

            OptionSelector {
                width: parent.width
                text: "Default video quality"
                model: page.qualityLabels
                selectedIndex: Math.max(0, page.qualityHeights.indexOf(page.app.defaultQuality))
                onSelectedIndexChanged: {
                    if (page.qualityHeights[selectedIndex] !== page.app.defaultQuality) {
                        page.app.setSetting("defaultQuality", page.qualityHeights[selectedIndex]);
                    }
                }
            }

            Label {
                text: "Home and search"
                textSize: Label.Large
            }

            ListItem {
                width: parent.width
                height: units.gu(8)

                ListItemLayout {
                    title.text: "Disable feed"
                    subtitle.text: "Show only the search bar on the Home tab"

                    Switch {
                        SlotsLayout.position: SlotsLayout.Trailing
                        checked: page.app.feedDisabled
                        onClicked: page.app.setSetting("feedDisabled", checked)
                    }
                }
            }

            ListItem {
                width: parent.width
                height: units.gu(8)

                ListItemLayout {
                    title.text: "Open YouTube links from search"
                    subtitle.text: "Paste a video or channel link in the search bar to open it"

                    Switch {
                        SlotsLayout.position: SlotsLayout.Trailing
                        checked: page.app.searchUrls
                        onClicked: page.app.setSetting("searchUrls", checked)
                    }
                }
            }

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

            OptionSelector {
                width: parent.width
                text: "Branch"
                model: page.labelsOf(page.ytdlpChannels)
                selectedIndex: page.indexOfId(page.ytdlpChannels, page.app.ytdlpChannel, 0)
                onSelectedIndexChanged: {
                    if (page.ytdlpChannels.length > 0 && page.ytdlpChannels[selectedIndex].id !== page.app.ytdlpChannel) {
                        page.app.setSetting("ytdlpChannel", page.ytdlpChannels[selectedIndex].id);
                    }
                }
            }

            Row {
                width: parent.width
                spacing: units.gu(1)

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Upgrade yt-dlp"
                    color: theme.palette.normal.positive
                    enabled: !page.ytdlpWorking && !page.quickjsWorking
                    onClicked: page.upgrade("backend.update_engine", [page.app.ytdlpChannel], "ytdlpWorking", "ytdlpStatus", "ytdlpVersion", "yt-dlp")
                }

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Remove"
                    color: theme.palette.normal.negative
                    enabled: !page.ytdlpWorking && !page.quickjsWorking && page.ytdlpVersion !== ""
                    onClicked: page.confirmRemove("backend.remove_engine", "ytdlpVersion", "ytdlpStatus", "yt-dlp")
                }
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

            OptionSelector {
                width: parent.width
                text: "Architecture"
                model: page.labelsOf(page.architectures)
                selectedIndex: page.indexOfId(page.architectures, page.selectedArch(), 0)
                onSelectedIndexChanged: {
                    if (page.architectures.length > 0 && page.architectures[selectedIndex].id !== page.selectedArch()) {
                        page.app.setSetting("quickjsArch", page.architectures[selectedIndex].id);
                    }
                }
            }

            Loader {
                width: parent.width
                active: page.releasesReady

                sourceComponent: OptionSelector {
                    text: "Version"
                    model: page.labelsOf(page.quickjsReleases)
                    selectedIndex: page.indexOfId(page.quickjsReleases, page.app.quickjsRelease, 0)
                    onSelectedIndexChanged: {
                        if (page.quickjsReleases[selectedIndex].id !== page.app.quickjsRelease) {
                            page.app.setSetting("quickjsRelease", page.quickjsReleases[selectedIndex].id);
                        }
                    }
                }
            }

            Row {
                width: parent.width
                spacing: units.gu(1)

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Upgrade QuickJS-NG"
                    color: theme.palette.normal.positive
                    enabled: !page.ytdlpWorking && !page.quickjsWorking
                    onClicked: page.upgrade("backend.update_quickjs", [page.selectedArch(), page.app.quickjsRelease], "quickjsWorking", "quickjsStatus", "quickjsVersion", "QuickJS-NG")
                }

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Remove"
                    color: theme.palette.normal.negative
                    enabled: !page.ytdlpWorking && !page.quickjsWorking && page.quickjsVersion !== ""
                    onClicked: page.confirmRemove("backend.remove_quickjs", "quickjsVersion", "quickjsStatus", "QuickJS-NG")
                }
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
                text: "Your local account, likes, dislikes, subscriptions, history, playlists and downloads."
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
        }
    }
}
