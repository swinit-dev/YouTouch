import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Page {
    id: page
    property var app
    property var py
    property string innerpyVersion: ""
    property string ytdlpVersion: ""
    property string quickjsVersion: ""
    property string engineError: ""
    property string innerpyStatus: ""
    property string allStatus: ""
    property string ytdlpStatus: ""
    property string quickjsStatus: ""
    property string dataStatus: ""
    property bool innerpyWorking: false
    property bool ytdlpWorking: false
    property bool quickjsWorking: false
    property bool dataBusy: false
    property string pendingImport: ""
    readonly property var architectures: [
        {id: "arm64", label: "ARM64"},
        {id: "amd64", label: "AMD64"},
        {id: "armhf", label: "ARMHF"}
    ]
    readonly property bool busy: page.innerpyWorking || page.ytdlpWorking || page.quickjsWorking
    readonly property var innerpyBranches: [
        {id: "stable", label: "Stable"},
        {id: "nightly", label: "Nightly"},
        {id: "dev", label: "Dev"}
    ]
    readonly property var engineLabels: ({
        innerpy: "InnerPy",
        ytdlp: "yt-dlp",
        frontends: "Piped / Invidious"
    })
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

    function askPassword(mode) {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PasswordDialog.qml"), page, {app: page.app, mode: mode});
        dialog.accepted.connect(page.app.reloadSettings);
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
            page.innerpyVersion = info.innerpy;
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

    function engineLabel(id) {
        return page.engineLabels[id] || id;
    }

    function moveEngine(index, offset) {
        var order = page.app.engineOrder.slice();
        var target = index + offset;
        if (target < 0 || target >= order.length) {
            return;
        }
        var moved = order[index];
        order[index] = order[target];
        order[target] = moved;
        page.app.setSetting("engineOrder", order);
    }

    function updateAll() {
        var steps = [
            {method: "backend.update_innerpy", args: [page.app.innerpyBranch], working: "innerpyWorking", status: "innerpyStatus", version: "innerpyVersion", name: "InnerPy"},
            {method: "backend.update_engine", args: [page.app.ytdlpChannel], working: "ytdlpWorking", status: "ytdlpStatus", version: "ytdlpVersion", name: "yt-dlp"},
            {method: "backend.update_quickjs", args: [page.selectedArch(), page.app.quickjsRelease], working: "quickjsWorking", status: "quickjsStatus", version: "quickjsVersion", name: "QuickJS-NG"}
        ];
        var failed = [];
        page.allStatus = "Updating components...";
        function next(position) {
            if (position >= steps.length) {
                page.allStatus = failed.length === 0 ? "All components are up to date" : "Some components failed: " + failed.join(", ");
                return;
            }
            var step = steps[position];
            page[step.working] = true;
            page[step.status] = "Checking for updates...";
            page.py.call(step.method, step.args, function(reply) {
                page[step.working] = false;
                if (reply.status === "updated") {
                    page[step.version] = reply.version;
                    page[step.status] = step.name + " updated to " + reply.version;
                    if (step.name === "yt-dlp") {
                        page.engineError = "";
                    }
                } else if (reply.status === "up_to_date") {
                    page[step.status] = step.name + " is already up to date";
                } else {
                    page[step.status] = reply.message;
                    failed.push(step.name);
                }
                next(position + 1);
            });
        }
        next(0);
    }

    function confirmRemove(method, versionProperty, statusProperty, name) {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/ConfirmDialog.qml"), page, {
            title: "Remove " + name + "?",
            text: name + " will be deleted from this device. " + (name === "InnerPy"
                ? "Search, channels and videos will not load until it is installed again."
                : "Videos may not play until it is installed again."),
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
                text: "Components"
                textSize: Label.Large
            }

            Button {
                width: parent.width
                text: "Update all"
                color: theme.palette.normal.positive
                enabled: !page.busy
                onClicked: page.updateAll()
            }

            Label {
                width: parent.width
                visible: page.allStatus !== ""
                text: page.allStatus
                wrapMode: Text.WordWrap
            }

            Label {
                text: "InnerPy"
                textSize: Label.Large
            }

            Label {
                width: parent.width
                text: page.innerpyVersion !== "" ? "Installed version: " + page.innerpyVersion : "Not installed"
                wrapMode: Text.WordWrap
            }

            OptionSelector {
                width: parent.width
                text: "Branch"
                model: page.labelsOf(page.innerpyBranches)
                selectedIndex: page.indexOfId(page.innerpyBranches, page.app.innerpyBranch, 0)
                onSelectedIndexChanged: {
                    if (page.innerpyBranches[selectedIndex].id !== page.app.innerpyBranch) {
                        page.app.setSetting("innerpyBranch", page.innerpyBranches[selectedIndex].id);
                    }
                }
            }

            Row {
                width: parent.width
                spacing: units.gu(1)

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Update InnerPy"
                    color: theme.palette.normal.positive
                    enabled: !page.busy
                    onClicked: page.upgrade("backend.update_innerpy", [page.app.innerpyBranch], "innerpyWorking", "innerpyStatus", "innerpyVersion", "InnerPy")
                }

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Remove"
                    color: theme.palette.normal.negative
                    enabled: !page.busy && page.innerpyVersion !== ""
                    onClicked: page.confirmRemove("backend.remove_innerpy", "innerpyVersion", "innerpyStatus", "InnerPy")
                }
            }

            ActivityIndicator {
                running: page.innerpyWorking
            }

            Label {
                width: parent.width
                visible: page.innerpyStatus !== ""
                text: page.innerpyStatus
                wrapMode: Text.WordWrap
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
                    text: "Update yt-dlp"
                    color: theme.palette.normal.positive
                    enabled: !page.busy
                    onClicked: page.upgrade("backend.update_engine", [page.app.ytdlpChannel], "ytdlpWorking", "ytdlpStatus", "ytdlpVersion", "yt-dlp")
                }

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Remove"
                    color: theme.palette.normal.negative
                    enabled: !page.busy && page.ytdlpVersion !== ""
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
                    text: "Update QuickJS-NG"
                    color: theme.palette.normal.positive
                    enabled: !page.busy
                    onClicked: page.upgrade("backend.update_quickjs", [page.selectedArch(), page.app.quickjsRelease], "quickjsWorking", "quickjsStatus", "quickjsVersion", "QuickJS-NG")
                }

                Button {
                    width: (parent.width - parent.spacing) / 2
                    text: "Remove"
                    color: theme.palette.normal.negative
                    enabled: !page.busy && page.quickjsVersion !== ""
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
                text: "Playback engines"
                textSize: Label.Large
            }

            Label {
                width: parent.width
                text: "Videos are looked up with the first engine. If it fails, the next one is tried."
                wrapMode: Text.WordWrap
                textSize: Label.Small
                color: theme.palette.normal.backgroundSecondaryText
            }

            Repeater {
                model: page.app.engineOrder

                ListItem {
                    width: column.width
                    height: units.gu(7)

                    ListItemLayout {
                        title.text: (index + 1) + ". " + page.engineLabel(modelData)

                        Row {
                            SlotsLayout.position: SlotsLayout.Trailing
                            spacing: units.gu(1)

                            AbstractButton {
                                width: units.gu(5)
                                height: units.gu(5)
                                enabled: index > 0
                                opacity: enabled ? 1 : 0.3
                                onClicked: page.moveEngine(index, -1)

                                Icon {
                                    anchors.centerIn: parent
                                    width: units.gu(2.5)
                                    height: width
                                    name: "go-up"
                                }
                            }

                            AbstractButton {
                                width: units.gu(5)
                                height: units.gu(5)
                                enabled: index < page.app.engineOrder.length - 1
                                opacity: enabled ? 1 : 0.3
                                onClicked: page.moveEngine(index, 1)

                                Icon {
                                    anchors.centerIn: parent
                                    width: units.gu(2.5)
                                    height: width
                                    name: "go-down"
                                }
                            }
                        }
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
                text: "Shorts"
                textSize: Label.Large
            }

            ListItem {
                width: parent.width
                height: units.gu(8)

                ListItemLayout {
                    title.text: "Disable Shorts"
                    subtitle.text: "Hide the Shorts tab. Shorts links open as normal videos"

                    Switch {
                        SlotsLayout.position: SlotsLayout.Trailing
                        checked: page.app.shortsDisabled
                        onClicked: page.app.setSetting("shortsDisabled", checked)
                    }
                }
            }

            Label {
                text: "Security"
                textSize: Label.Large
            }

            Label {
                width: parent.width
                text: page.app.settingsLocked
                    ? "A password is asked before the settings open."
                    : "Ask for a password before the settings open, for example to keep Shorts disabled."
                wrapMode: Text.WordWrap
                textSize: Label.Small
                color: theme.palette.normal.backgroundSecondaryText
            }

            Button {
                text: page.app.settingsLocked ? "Change password" : "Set password"
                onClicked: page.askPassword(page.app.settingsLocked ? "change" : "create")
            }

            Button {
                visible: page.app.settingsLocked
                text: "Remove password"
                onClicked: page.askPassword("remove")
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
