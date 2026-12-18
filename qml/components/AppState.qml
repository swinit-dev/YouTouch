import QtQuick 2.12
import Lomiri.Components.Popups 1.3

QtObject {
    id: app
    property var py
    property var stack
    property var playback
    property string version: ""
    property string description: "The native YouTube app for Ubuntu Touch"
    property bool wide: false
    property bool ready: false
    property var pendingLinks: []
    property bool hasProfile: false
    property string username: ""
    property string avatar: ""
    property var interests: []
    property var downloadStates: ({})
    property var jobs: ({})
    property int lastJob: 0
    property int defaultQuality: 0
    property bool searchUrls: true
    property bool feedDisabled: false
    property bool shortsDisabled: false
    property bool settingsLocked: false
    property bool autoRepeat: false
    property string ytdlpChannel: "stable"
    property string innerpyBranch: "stable"
    property var engineOrder: ["ytdlp", "innerpy", "frontends"]
    property string quickjsArch: ""
    property string deviceArch: ""
    readonly property string effectiveArch: app.quickjsArch !== "" ? app.quickjsArch : app.deviceArch
    property string quickjsRelease: "latest"
    property int speedIndex: 2
    property bool speedUnsupported: false
    property var categories: [
        {label: "Music", query: "trending music"},
        {label: "Gaming", query: "gaming highlights"},
        {label: "News", query: "news today"},
        {label: "Technology", query: "tech news"},
        {label: "Sports", query: "sports highlights"},
        {label: "Science", query: "science explained"},
        {label: "Cooking", query: "cooking recipes"},
        {label: "Podcasts", query: "podcast full episode"}
    ]

    signal downloadChanged(string videoId)
    signal libraryChanged()
    signal shortRequested(string videoId)
    signal dataReplaced()
    signal exportFinished(bool ok, string value)

    function applyProfile(profile) {
        app.hasProfile = profile.exists;
        app.username = profile.username;
        app.avatar = profile.avatar !== "" ? "file://" + profile.avatar : "";
        app.interests = profile.interests;
    }

    function applySettings(settings) {
        app.defaultQuality = settings.defaultQuality;
        app.searchUrls = settings.searchUrls;
        app.feedDisabled = settings.feedDisabled;
        app.shortsDisabled = settings.shortsDisabled;
        app.settingsLocked = settings.settingsLocked;
        app.autoRepeat = settings.autoRepeat;
        app.ytdlpChannel = settings.ytdlpChannel;
        app.innerpyBranch = settings.innerpyBranch;
        app.engineOrder = settings.engineOrder;
        app.quickjsArch = settings.quickjsArch;
        app.deviceArch = settings.deviceArch;
        app.quickjsRelease = settings.quickjsRelease;
    }

    function request(method, args, callback) {
        app.lastJob = app.lastJob + 1;
        var id = app.lastJob;
        app.jobs[id] = callback;
        app.py.call("backend.start_job", [id, method, args], function(reply) {});
        return id;
    }

    function cancelRequest(id) {
        if (!id || !app.jobs[id]) {
            return;
        }
        delete app.jobs[id];
        app.py.call("backend.cancel_job", [id], function(reply) {});
    }

    function jobFinished(id, reply) {
        var callback = app.jobs[id];
        if (!callback) {
            return;
        }
        delete app.jobs[id];
        callback(reply);
    }

    function setSetting(key, value) {
        app.py.call("backend.settings_set", [key, value], function(settings) {
            app.applySettings(settings);
        });
    }

    function setDownloadState(videoId, state, percent, message) {
        var copy = {};
        for (var key in app.downloadStates) {
            copy[key] = app.downloadStates[key];
        }
        copy[videoId] = {state: state, percent: percent, message: message};
        app.downloadStates = copy;
        app.downloadChanged(videoId);
        if (state === "done") {
            app.libraryChanged();
        }
    }

    function openVideo(video) {
        app.playback.open(video, false);
        app.stack.push(Qt.resolvedUrl("../pages/PlayerPage.qml"), {app: app});
    }

    function prefetch(videoId, isShort) {
        if (videoId) {
            app.py.call("backend.prefetch", [videoId, !!isShort], function(reply) {});
        }
    }

    function openVideoById(videoId) {
        app.openVideo({
            videoId: videoId,
            title: "",
            channel: "",
            channelId: "",
            channelAvatar: "",
            thumbnail: "https://i.ytimg.com/vi/" + videoId + "/mqdefault.jpg",
            duration: ""
        });
    }

    function openChannel(channel) {
        app.stack.push(Qt.resolvedUrl("../pages/ChannelPage.qml"), {app: app, channel: channel});
    }

    function openShort(videoId) {
        if (app.shortsDisabled) {
            app.openVideoById(videoId);
            return;
        }
        while (app.stack.depth > 1) {
            app.stack.pop();
        }
        app.shortRequested(videoId);
    }

    function openLink(text) {
        app.request("open_url", [text], function(reply) {
            if (reply.type === "video" && reply.short) {
                app.openShort(reply.videoId);
            } else if (reply.type === "video") {
                app.openVideoById(reply.videoId);
            } else if (reply.type === "channel") {
                app.openChannel(reply.channel);
            }
        });
    }

    function receiveLink(text) {
        if (!app.ready) {
            app.pendingLinks = app.pendingLinks.concat([text]);
            return;
        }
        app.openLink(text);
    }

    function consumePending() {
        var links = app.pendingLinks;
        app.pendingLinks = [];
        if (links.length > 0) {
            app.openLink(links[links.length - 1]);
        }
    }

    function openSearch() {
        app.stack.push(Qt.resolvedUrl("../pages/SearchPage.qml"), {app: app});
    }

    function openSettings() {
        if (!app.settingsLocked) {
            app.pushSettings();
            return;
        }
        var dialog = PopupUtils.open(Qt.resolvedUrl("PasswordDialog.qml"), app.stack, {app: app, mode: "verify"});
        dialog.accepted.connect(app.pushSettings);
    }

    function pushSettings() {
        app.stack.push(Qt.resolvedUrl("../pages/SettingsPage.qml"), {app: app, py: app.py});
    }

    function reloadSettings() {
        app.py.call("backend.settings_get", [], function(settings) {
            app.applySettings(settings);
        });
    }

    function openProfile(firstRun) {
        app.stack.push(Qt.resolvedUrl("../pages/ProfilePage.qml"), {app: app, firstRun: firstRun});
    }

    function openInfo() {
        app.stack.push(Qt.resolvedUrl("../pages/InfoPage.qml"), {app: app});
    }

    function openDownloads() {
        app.stack.push(Qt.resolvedUrl("../pages/DownloadsPage.qml"), {app: app});
    }

    function openLiked() {
        app.stack.push(Qt.resolvedUrl("../pages/LikedPage.qml"), {app: app});
    }

    function openHistory() {
        app.stack.push(Qt.resolvedUrl("../pages/HistoryPage.qml"), {app: app});
    }

    function openContinue() {
        app.stack.push(Qt.resolvedUrl("../pages/ContinuePage.qml"), {app: app});
    }

    function openPlaylists() {
        app.stack.push(Qt.resolvedUrl("../pages/PlaylistsPage.qml"), {app: app});
    }

    function openPlaylist(playlistId, name) {
        app.stack.push(Qt.resolvedUrl("../pages/PlaylistPage.qml"), {app: app, playlistId: playlistId, name: name});
    }

    function openAddToPlaylist(video) {
        app.stack.push(Qt.resolvedUrl("../pages/AddToPlaylistPage.qml"), {app: app, video: video});
    }
}
