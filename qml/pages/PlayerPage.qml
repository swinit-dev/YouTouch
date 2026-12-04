import QtQuick 2.12
import QtQuick.Layouts 1.3
import QtQuick.Window 2.2
import QtMultimedia 5.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import "../components"

Page {
    id: page
    property var app
    property var video
    property string errorText: ""
    property bool loading: true
    property bool fullscreen: false
    property bool controlsVisible: true
    property var hostWindow: null
    property int previousVisibility: Window.AutomaticVisibility
    property var formats: []
    property string defaultUrl: ""
    property int qualityIndex: 0
    property real resumeAt: 0
    property bool historyRecorded: false
    property real lastSavedPosition: -1
    property real probeTime: 0
    property real probePosition: 0
    property int probeFailures: 0
    property int rating: 0
    property bool subscribed: false
    property bool downloaded: false
    property string downloadState: ""
    property real downloadPercent: 0
    property var speeds: [0.5, 0.75, 1, 1.25, 1.5, 2]
    readonly property bool localMedia: !!page.video.localFile
    readonly property bool audioOnly: page.video.localKind === "audio"
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property bool wideLayout: page.app.wide && !page.fullscreen
    readonly property string watchUrl: "https://www.youtube.com/watch?v=" + page.video.videoId

    header: PageHeader {
        id: header
        title: "Player"
        visible: !page.fullscreen
        trailingActionBar.actions: [
            Action {
                iconName: "settings"
                text: "Settings"
                onTriggered: page.openSettings()
            }
        ]
    }

    Shortcut {
        sequence: "Space"
        enabled: page.active
        onActivated: page.togglePlayback()
    }

    Shortcut {
        sequence: "K"
        enabled: page.active
        onActivated: page.togglePlayback()
    }

    Shortcut {
        sequence: "Left"
        enabled: page.active
        onActivated: page.skip(-5000)
    }

    Shortcut {
        sequence: "Right"
        enabled: page.active
        onActivated: page.skip(5000)
    }

    Shortcut {
        sequence: "J"
        enabled: page.active
        onActivated: page.skip(-10000)
    }

    Shortcut {
        sequence: "L"
        enabled: page.active
        onActivated: page.skip(10000)
    }

    Shortcut {
        sequence: "F"
        enabled: page.active && !page.audioOnly
        onActivated: page.setFullscreen(!page.fullscreen)
    }

    Shortcut {
        sequence: "Escape"
        enabled: page.active && page.fullscreen
        onActivated: page.setFullscreen(false)
    }

    Shortcut {
        sequence: "M"
        enabled: page.active
        onActivated: player.muted = !player.muted
    }

    Toast {
        id: toast
    }

    TextEdit {
        id: clipboardHelper
        visible: false
    }

    Loader {
        id: inhibitorLoader
        source: Qt.resolvedUrl("../components/ScreenInhibitor.qml")
    }

    Binding {
        target: inhibitorLoader.item
        property: "keepAwake"
        value: page.playing && Qt.application.active
        when: inhibitorLoader.item !== null
    }

    Timer {
        interval: 10000
        repeat: true
        running: page.playing
        onTriggered: page.saveProgress()
    }

    Timer {
        id: reapplyTimer
        interval: 400
        onTriggered: {
            player.playbackRate = page.wantedRate();
            page.probeTime = 0;
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: page.playing && page.wantedRate() !== 1 && !seekBar.dragging
        onRunningChanged: page.probeTime = 0
        onTriggered: page.probeSpeed()
    }

    function formatTime(milliseconds) {
        var total = Math.max(0, Math.floor(milliseconds / 1000));
        var hours = Math.floor(total / 3600);
        var minutes = Math.floor((total % 3600) / 60);
        var seconds = total % 60;
        var pad = function(value) {
            return value < 10 ? "0" + value : String(value);
        };
        return hours > 0 ? hours + ":" + pad(minutes) + ":" + pad(seconds) : minutes + ":" + pad(seconds);
    }

    function setFullscreen(value) {
        if (value === page.fullscreen) {
            return;
        }
        if (page.hostWindow) {
            if (value) {
                page.previousVisibility = page.hostWindow.visibility;
            }
            page.hostWindow.visibility = value ? Window.FullScreen : page.previousVisibility;
        }
        page.fullscreen = value;
        page.controlsVisible = true;
    }

    function skip(milliseconds) {
        if (player.duration <= 0) {
            return;
        }
        player.seek(Math.max(0, Math.min(player.duration, player.position + milliseconds)));
    }

    function togglePlayback() {
        if (player.playbackState === MediaPlayer.PlayingState) {
            player.pause();
        } else {
            player.play();
        }
        page.controlsVisible = true;
    }

    function meta() {
        return {
            title: page.video.title || "",
            channel: page.video.channel || "",
            channelId: page.video.channelId || "",
            channelAvatar: page.video.channelAvatar || "",
            thumbnail: page.video.thumbnail || "",
            duration: page.video.duration || ""
        };
    }

    function qualityLabels() {
        return ["Auto"].concat(page.formats.map(function(format) {
            return format.height + "p";
        }));
    }

    function chooseQuality(index) {
        page.qualityIndex = index;
        page.resumeAt = player.position;
        player.source = index === 0 ? page.defaultUrl : page.formats[index - 1].url;
        player.play();
    }

    function chooseInitialSource() {
        var wanted = page.app.defaultQuality;
        var index = 0;
        if (wanted > 0) {
            for (var i = 0; i < page.formats.length; i++) {
                if (page.formats[i].height === wanted) {
                    index = i + 1;
                    break;
                }
            }
        }
        page.qualityIndex = index;
        player.source = index === 0 ? page.defaultUrl : page.formats[index - 1].url;
        page.applySpeed();
        player.play();
    }

    function wantedRate() {
        return page.app.speedUnsupported ? 1 : page.speeds[page.app.speedIndex];
    }

    function resetProbe() {
        page.probeTime = 0;
        page.probeFailures = 0;
    }

    function applySpeed() {
        var rate = page.wantedRate();
        if (player.playbackRate !== rate) {
            console.log("[youtouch] setting playback rate to " + rate);
            player.playbackRate = rate;
        }
    }

    function reapplySpeed() {
        console.log("[youtouch] reapplying playback rate");
        player.playbackRate = 1;
        reapplyTimer.restart();
    }

    function probeSpeed() {
        var rate = page.wantedRate();
        var now = Date.now();
        var position = player.position;
        if (page.probeTime > 0) {
            var wall = now - page.probeTime;
            var media = position - page.probePosition;
            if (wall > 2000 && media >= 0) {
                var ratio = media / wall;
                console.log("[youtouch] speed probe: wanted " + rate + ", measured " + ratio.toFixed(2));
                if (Math.abs(ratio - 1) < 0.15) {
                    page.probeFailures = page.probeFailures + 1;
                    if (page.probeFailures === 1) {
                        page.reapplySpeed();
                    } else {
                        page.app.speedUnsupported = true;
                        page.app.speedIndex = 2;
                        player.playbackRate = 1;
                        toast.show("The system media player does not support changing the speed");
                    }
                } else {
                    page.probeFailures = 0;
                }
            }
        }
        page.probeTime = now;
        page.probePosition = position;
    }

    function chooseSpeed(index) {
        page.app.speedIndex = index;
        page.resetProbe();
        page.applySpeed();
    }

    function chooseRepeat(value) {
        page.app.setSetting("autoRepeat", value);
    }

    function openSettings() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PlayerSettingsDialog.qml"), page, {
            qualityLabels: page.qualityLabels(),
            qualityIndex: page.qualityIndex,
            localMedia: page.localMedia,
            speedIndex: page.app.speedIndex,
            speedLocked: page.app.speedUnsupported,
            repeat: page.app.autoRepeat
        });
        dialog.qualityChosen.connect(page.chooseQuality);
        dialog.speedChosen.connect(page.chooseSpeed);
        dialog.repeatChosen.connect(page.chooseRepeat);
    }

    function recordHistory() {
        if (page.historyRecorded) {
            return;
        }
        page.historyRecorded = true;
        page.app.py.call("backend.history_add", [page.video.videoId, page.meta()], function(reply) {});
    }

    function saveProgress() {
        var duration = player.duration;
        var position = player.position;
        if (duration <= 0 || page.loading || page.errorText !== "") {
            return;
        }
        if (position >= duration - 10000) {
            page.lastSavedPosition = -1;
            page.app.py.call("backend.progress_clear", [page.video.videoId], function(reply) {});
            return;
        }
        if (position < 5000 || Math.abs(position - page.lastSavedPosition) < 2000) {
            return;
        }
        page.lastSavedPosition = position;
        page.app.py.call("backend.progress_save", [page.video.videoId, position, duration, page.meta()], function(reply) {});
    }

    function finished() {
        page.lastSavedPosition = -1;
        page.app.py.call("backend.progress_clear", [page.video.videoId], function(reply) {});
        if (page.app.autoRepeat) {
            player.stop();
            player.play();
        }
    }

    function copyLink() {
        clipboardHelper.text = page.watchUrl;
        clipboardHelper.selectAll();
        clipboardHelper.copy();
        toast.show("Link copied");
    }

    function shareLink() {
        page.app.stack.push(Qt.resolvedUrl("ShareLinkPage.qml"), {app: page.app, link: page.watchUrl});
    }

    function openShare() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/ShareDialog.qml"), page, {});
        dialog.copyRequested.connect(page.copyLink);
        dialog.shareRequested.connect(page.shareLink);
    }

    function addToPlaylist() {
        var info = page.meta();
        info.videoId = page.video.videoId;
        page.app.openAddToPlaylist(info);
    }

    function loadDetails() {
        page.app.py.call("backend.video_info", [page.video.videoId], function(reply) {
            try {
                if (reply.error || page.video.title) {
                    return;
                }
                page.video = reply.video;
                page.app.py.call("backend.library_state", [page.video.videoId, page.video.channelId || ""], function(state) {
                    try {
                        page.subscribed = state.subscribed;
                    } catch (error) {
                        console.log("[youtouch] state reply dropped: " + error);
                    }
                });
            } catch (error) {
                console.log("[youtouch] details reply dropped: " + error);
            }
        });
    }

    function begin() {
        if (page.localMedia) {
            page.loading = false;
            page.downloaded = true;
            player.source = "file://" + page.video.localFile;
            player.play();
            return;
        }
        if (!page.video.title) {
            page.loadDetails();
        }
        page.app.py.call("backend.resolve", [page.video.videoId], function(reply) {
            try {
                page.loading = false;
                if (reply.error) {
                    page.errorText = reply.error;
                    return;
                }
                if (!page.video.title && reply.title) {
                    page.video = {
                        videoId: page.video.videoId,
                        title: reply.title,
                        channel: page.video.channel || reply.channel || "",
                        channelId: page.video.channelId || "",
                        channelAvatar: page.video.channelAvatar || "",
                        thumbnail: page.video.thumbnail || "",
                        duration: page.video.duration || ""
                    };
                }
                page.formats = reply.formats || [];
                page.defaultUrl = reply.url;
                page.chooseInitialSource();
            } catch (error) {
                console.log("[youtouch] resolve reply dropped: " + error);
            }
        });
    }

    function rate(value) {
        var target = page.rating === value ? 0 : value;
        page.app.py.call("backend.rate", [page.video.videoId, target, page.meta()], function(reply) {
            try {
                page.rating = reply.rating;
                page.app.libraryChanged();
            } catch (error) {
                console.log("[youtouch] rate reply dropped: " + error);
            }
        });
    }

    function toggleSubscription() {
        if (!page.video.channelId) {
            return;
        }
        page.app.py.call("backend.toggle_subscription", [page.video.channelId, page.video.channel || "", page.video.channelAvatar || ""], function(reply) {
            try {
                page.subscribed = reply.subscribed;
                page.app.libraryChanged();
            } catch (error) {
                console.log("[youtouch] subscribe reply dropped: " + error);
            }
        });
    }

    function currentHeight() {
        return page.qualityIndex === 0 || page.formats.length === 0 ? 0 : page.formats[page.qualityIndex - 1].height;
    }

    function startDownload() {
        if (page.downloaded || page.downloadState === "downloading" || page.localMedia) {
            return;
        }
        var height = page.currentHeight();
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/DownloadFormatDialog.qml"), page, {
            videoLabel: height > 0 ? "Video (" + height + "p)" : "Video"
        });
        dialog.chosen.connect(page.beginDownload);
    }

    function beginDownload(kind) {
        page.downloadState = "downloading";
        page.downloadPercent = 0;
        page.errorText = "";
        page.app.py.call("backend.download_start", [page.video.videoId, page.meta(), page.currentHeight(), kind], function(reply) {});
    }

    function openChannel() {
        if (!page.video.channelId) {
            return;
        }
        page.app.openChannel({
            channelId: page.video.channelId,
            name: page.video.channel || "",
            avatar: page.video.channelAvatar || ""
        });
    }

    Connections {
        target: page.app
        onDownloadChanged: {
            if (videoId !== page.video.videoId) {
                return;
            }
            var state = page.app.downloadStates[videoId];
            page.downloadState = state.state;
            page.downloadPercent = state.percent;
            if (state.state === "done") {
                page.downloaded = true;
            } else if (state.state === "error") {
                page.errorText = "Download failed: " + state.message;
            }
        }
    }

    Component.onCompleted: {
        page.hostWindow = Window.window;
        var existing = page.app.downloadStates[page.video.videoId];
        if (existing) {
            page.downloadState = existing.state;
            page.downloadPercent = existing.percent;
        }
        page.app.py.call("backend.library_state", [page.video.videoId, page.video.channelId || ""], function(state) {
            try {
                page.rating = state.rating;
                page.subscribed = state.subscribed;
                page.downloaded = state.downloaded;
                page.resumeAt = state.position;
            } catch (error) {
                console.log("[youtouch] state reply dropped: " + error);
            }
            page.begin();
        });
    }

    Component.onDestruction: {
        if (page.fullscreen && page.hostWindow) {
            page.hostWindow.visibility = page.previousVisibility;
        }
        page.saveProgress();
        player.stop();
    }

    Flickable {
        id: scroller
        anchors {
            top: page.fullscreen ? page.top : header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        contentWidth: width
        contentHeight: layoutRoot.height
        flickableDirection: Flickable.VerticalFlick
        interactive: !page.fullscreen
        clip: true

        Item {
            id: layoutRoot
            width: scroller.width
            height: page.fullscreen ? stage.height : (page.wideLayout ? Math.max(stage.height, details.height) : stage.height + details.height)

            Rectangle {
                id: stage
                x: 0
                y: 0
                width: page.wideLayout ? Math.floor(layoutRoot.width * 0.64) : layoutRoot.width
                height: page.fullscreen ? scroller.height : Math.min(width * 9 / 16, page.height * 0.8)
                color: "black"

                Image {
                    anchors.fill: parent
                    visible: page.audioOnly
                    source: page.video.thumbnail || ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }

                Video {
                    id: player
                    anchors.fill: parent
                    visible: !page.audioOnly
                    fillMode: VideoOutput.PreserveAspectFit

                    onStatusChanged: {
                        if (status === MediaPlayer.Loaded || status === MediaPlayer.Buffered) {
                            page.applySpeed();
                            if (page.resumeAt > 0) {
                                player.seek(page.resumeAt);
                                page.resumeAt = 0;
                            }
                        } else if (status === MediaPlayer.EndOfMedia) {
                            page.finished();
                        }
                    }

                    onPlaybackStateChanged: {
                        if (playbackState === MediaPlayer.PlayingState) {
                            page.applySpeed();
                            page.recordHistory();
                        } else {
                            page.saveProgress();
                        }
                    }

                    onErrorChanged: {
                        if (error !== MediaPlayer.NoError) {
                            page.errorText = "Player error: " + errorString;
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: page.controlsVisible = !page.controlsVisible
                    onDoubleClicked: page.skip(mouse.x < width / 2 ? -10000 : 10000)
                }

                ActivityIndicator {
                    anchors.centerIn: parent
                    running: page.loading
                }

                Rectangle {
                    id: controls
                    anchors {
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    height: units.gu(5.5)
                    color: "#99000000"
                    visible: !page.fullscreen || page.controlsVisible || player.playbackState !== MediaPlayer.PlayingState

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: units.gu(0.5)
                            rightMargin: units.gu(0.5)
                        }
                        spacing: units.gu(0.5)

                        ControlButton {
                            iconName: player.playbackState === MediaPlayer.PlayingState ? "media-playback-pause" : "media-playback-start"
                            onClicked: page.togglePlayback()
                        }

                        Label {
                            text: page.formatTime(seekBar.shownPosition)
                            color: "white"
                            textSize: Label.Small
                        }

                        Item {
                            id: seekBar
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            property bool dragging: false
                            property real dragFraction: 0
                            property real fraction: player.duration > 0 ? Math.min(1, player.position / player.duration) : 0
                            property real shownFraction: (dragging || settle.running) ? dragFraction : fraction
                            property real shownPosition: shownFraction * player.duration

                            Timer {
                                id: settle
                                interval: 900
                            }

                            Rectangle {
                                id: track
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width
                                height: units.dp(3)
                                radius: height / 2
                                color: "#66ffffff"
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: track.width * seekBar.shownFraction
                                height: track.height
                                radius: track.radius
                                color: "#e62117"
                            }

                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                x: track.width * seekBar.shownFraction - width / 2
                                width: units.gu(1.6)
                                height: width
                                radius: width / 2
                                color: "#e62117"
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: player.duration > 0
                                preventStealing: true

                                function fractionAt(position) {
                                    return Math.max(0, Math.min(1, position / width));
                                }

                                onPressed: {
                                    seekBar.dragFraction = fractionAt(mouse.x);
                                    seekBar.dragging = true;
                                    page.controlsVisible = true;
                                }
                                onPositionChanged: seekBar.dragFraction = fractionAt(mouse.x)
                                onReleased: {
                                    player.seek(seekBar.dragFraction * player.duration);
                                    seekBar.dragging = false;
                                    settle.restart();
                                }
                                onCanceled: seekBar.dragging = false
                            }
                        }

                        Label {
                            text: page.formatTime(player.duration)
                            color: "white"
                            textSize: Label.Small
                        }

                        Label {
                            visible: page.wantedRate() !== 1
                            text: page.wantedRate() + "x"
                            color: "white"
                            textSize: Label.Small
                        }

                        ControlButton {
                            visible: !page.audioOnly
                            iconName: page.fullscreen ? "view-restore" : "view-fullscreen"
                            onClicked: page.setFullscreen(!page.fullscreen)
                        }
                    }
                }
            }

            Column {
                id: details
                x: page.wideLayout ? stage.width : 0
                y: page.wideLayout ? 0 : stage.height
                width: layoutRoot.width - x
                visible: !page.fullscreen
                padding: units.gu(2)
                spacing: units.gu(1.5)

                Label {
                    width: details.width - units.gu(4)
                    text: page.video.title || ""
                    wrapMode: Text.WordWrap
                    textSize: Label.Large
                }

                RowLayout {
                    width: details.width - units.gu(4)
                    spacing: units.gu(1.5)

                    AvatarShape {
                        Layout.preferredWidth: units.gu(5)
                        Layout.preferredHeight: units.gu(5)
                        imageSource: page.video.channelAvatar || ""

                        MouseArea {
                            anchors.fill: parent
                            onClicked: page.openChannel()
                        }
                    }

                    Label {
                        Layout.fillWidth: true
                        text: page.video.channel || ""
                        elide: Text.ElideRight

                        MouseArea {
                            anchors.fill: parent
                            onClicked: page.openChannel()
                        }
                    }

                    Button {
                        text: page.subscribed ? "Subscribed" : "Subscribe"
                        iconName: "notification"
                        color: page.subscribed ? theme.palette.normal.base : "#e62117"
                        enabled: !!page.video.channelId
                        Layout.preferredWidth: page.subscribed ? units.gu(15) : units.gu(14)
                        onClicked: page.toggleSubscription()
                    }
                }

                Label {
                    width: details.width - units.gu(4)
                    visible: page.localMedia
                    text: "Local media"
                    color: theme.palette.normal.backgroundSecondaryText
                }

                Row {
                    width: details.width - units.gu(4)

                    ActionButton {
                        width: parent.width / 5
                        label: "Like"
                        iconName: "thumb-up"
                        active: page.rating === 1
                        onClicked: page.rate(1)
                    }

                    ActionButton {
                        width: parent.width / 5
                        label: "Dislike"
                        iconName: "thumb-down"
                        active: page.rating === -1
                        onClicked: page.rate(-1)
                    }

                    ActionButton {
                        width: parent.width / 5
                        label: page.downloaded ? "Saved" : (page.downloadState === "downloading" ? Math.round(page.downloadPercent) + "%" : "Download")
                        iconName: "document-save"
                        active: page.downloaded || page.downloadState === "downloading"
                        onClicked: page.startDownload()
                    }

                    ActionButton {
                        width: parent.width / 5
                        label: "Playlist"
                        iconName: "add-to-playlist"
                        onClicked: page.addToPlaylist()
                    }

                    ActionButton {
                        width: parent.width / 5
                        label: "Share"
                        iconName: "share"
                        onClicked: page.openShare()
                    }
                }

                Label {
                    width: details.width - units.gu(4)
                    visible: page.loading && !page.localMedia
                    text: "Loading stream, the first time can take a while..."
                    wrapMode: Text.WordWrap
                }

                Label {
                    width: details.width - units.gu(4)
                    visible: page.errorText !== ""
                    text: page.errorText
                    wrapMode: Text.WordWrap
                    color: theme.palette.normal.negative
                }
            }
        }
    }

    Timer {
        interval: 3500
        running: page.fullscreen && page.controlsVisible && player.playbackState === MediaPlayer.PlayingState && !seekBar.dragging
        onTriggered: page.controlsVisible = false
    }
}
