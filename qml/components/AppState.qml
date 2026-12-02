import QtQuick 2.12

QtObject {
    id: app
    property var py
    property var stack
    property bool hasProfile: false
    property string username: ""
    property string avatar: ""
    property var interests: []
    property var downloadStates: ({})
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
    signal dataReplaced()
    signal exportFinished(bool ok, string value)

    function applyProfile(profile) {
        app.hasProfile = profile.exists;
        app.username = profile.username;
        app.avatar = profile.avatar !== "" ? "file://" + profile.avatar : "";
        app.interests = profile.interests;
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
        app.stack.push(Qt.resolvedUrl("../pages/PlayerPage.qml"), {app: app, video: video});
    }

    function openChannel(channel) {
        app.stack.push(Qt.resolvedUrl("../pages/ChannelPage.qml"), {app: app, channel: channel});
    }

    function openSearch() {
        app.stack.push(Qt.resolvedUrl("../pages/SearchPage.qml"), {app: app});
    }

    function openSettings() {
        app.stack.push(Qt.resolvedUrl("../pages/SettingsPage.qml"), {app: app, py: app.py});
    }

    function openProfile(firstRun) {
        app.stack.push(Qt.resolvedUrl("../pages/ProfilePage.qml"), {app: app, firstRun: firstRun});
    }

    function openInfo() {
        app.stack.push(Qt.resolvedUrl("../pages/InfoPage.qml"), {app: app});
    }

    function openLiked() {
        app.stack.push(Qt.resolvedUrl("../pages/LikedPage.qml"), {app: app});
    }
}
