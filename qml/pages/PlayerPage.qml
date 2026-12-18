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
    readonly property var pb: page.app.playback
    readonly property var video: page.pb.video
    readonly property var player: page.pb.engine
    readonly property bool loading: page.pb.loading
    readonly property bool localMedia: page.pb.localMedia
    readonly property bool audioOnly: page.pb.audioOnly
    readonly property bool playing: page.pb.playing
    property string errorText: ""
    property bool fullscreen: false
    property bool controlsVisible: true
    property var hostWindow: null
    property int previousVisibility: Window.AutomaticVisibility
    property int rating: 0
    property bool subscribed: false
    property bool downloaded: false
    property string descriptionFor: ""
    property string descriptionText: ""
    property string statsText: ""
    property bool descriptionExpanded: false
    property string downloadState: ""
    property real downloadPercent: 0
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

    onActiveChanged: {
        page.pb.pageActive(page.active);
        if (page.active) {
            page.pb.attachSurface(videoSlot);
        } else {
            page.pb.detachSurface(videoSlot);
        }
    }

    Connections {
        target: page.pb
        onToastRequested: toast.show(text)
        onVideoChanged: {
            page.refreshState();
            page.loadDescription();
        }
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
        page.pb.skip(milliseconds);
    }

    function togglePlayback() {
        page.pb.togglePlayback();
        page.controlsVisible = true;
    }

    function meta() {
        return page.pb.meta();
    }

    function wantedRate() {
        return page.pb.wantedRate();
    }

    function currentHeight() {
        return page.pb.currentHeight();
    }

    function loadDescription() {
        var videoId = page.video.videoId;
        if (!videoId || page.localMedia || page.descriptionFor === videoId) {
            return;
        }
        page.descriptionFor = videoId;
        page.descriptionText = "";
        page.statsText = "";
        page.descriptionExpanded = false;
        page.app.request("video_info", [videoId], function(reply) {
            if (reply.error || page.descriptionFor !== videoId) {
                return;
            }
            var info = reply.video;
            page.descriptionText = (info.description || "").trim();
            var parts = [];
            if (info.viewsText) {
                parts.push(info.viewsText);
            }
            if (info.publishedText) {
                parts.push(info.publishedText);
            }
            page.statsText = parts.join("  ·  ");
        });
    }

    function refreshState() {
        if (!page.video.videoId) {
            return;
        }
        page.app.py.call("backend.library_state", [page.video.videoId, page.video.channelId || ""], function(state) {
            try {
                page.rating = state.rating;
                page.subscribed = state.subscribed;
                page.downloaded = state.downloaded || page.localMedia;
            } catch (error) {
                console.log("[youtouch] state reply dropped: " + error);
            }
        });
    }

    function chooseRepeat(value) {
        page.app.setSetting("autoRepeat", value);
    }

    function openSettings() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PlayerSettingsDialog.qml"), page, {
            qualityLabels: page.pb.qualityLabels(),
            qualityIndex: page.pb.qualityIndex,
            localMedia: page.localMedia,
            speedIndex: page.app.speedIndex,
            speedLocked: page.app.speedUnsupported,
            repeat: page.app.autoRepeat
        });
        dialog.qualityChosen.connect(page.pb.chooseQuality);
        dialog.speedChosen.connect(page.pb.chooseSpeed);
        dialog.repeatChosen.connect(page.chooseRepeat);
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
        page.refreshState();
        page.loadDescription();
        page.pb.attachSurface(videoSlot);
    }

    Component.onDestruction: {
        page.pb.detachSurface(videoSlot);
        if (page.fullscreen && page.hostWindow) {
            page.hostWindow.visibility = page.previousVisibility;
        }
        if (page.active) {
            page.pb.pageActive(false);
        }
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

                Item {
                    id: videoSlot
                    anchors.fill: parent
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
                    visible: !page.fullscreen || page.controlsVisible || !page.playing

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: units.gu(0.5)
                            rightMargin: units.gu(0.5)
                        }
                        spacing: units.gu(0.5)

                        ControlButton {
                            iconName: page.playing ? "media-playback-pause" : "media-playback-start"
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
                            property real fraction: page.pb.duration > 0 ? Math.min(1, page.pb.position / page.pb.duration) : 0
                            property real shownFraction: (dragging || settle.running) ? dragFraction : fraction
                            property real shownPosition: shownFraction * page.pb.duration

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
                                enabled: page.pb.duration > 0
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
                                    player.seek(seekBar.dragFraction * page.pb.duration);
                                    seekBar.dragging = false;
                                    settle.restart();
                                }
                                onCanceled: seekBar.dragging = false
                            }
                        }

                        Label {
                            text: page.formatTime(page.pb.duration)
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

                LomiriShape {
                    id: descriptionBox
                    width: details.width - units.gu(4)
                    height: descriptionColumn.height + units.gu(3)
                    visible: page.descriptionText !== "" || page.statsText !== ""
                    aspect: LomiriShape.Flat
                    radius: "medium"
                    backgroundColor: theme.palette.normal.base

                    Column {
                        id: descriptionColumn
                        anchors {
                            left: parent.left
                            right: parent.right
                            verticalCenter: parent.verticalCenter
                            margins: units.gu(1.5)
                        }
                        spacing: units.gu(0.75)

                        Label {
                            width: parent.width
                            visible: text !== ""
                            text: page.statsText
                            font.bold: true
                            textSize: Label.Small
                        }

                        Label {
                            id: descriptionLabel
                            width: parent.width
                            visible: text !== ""
                            text: page.descriptionText
                            textFormat: Text.PlainText
                            wrapMode: Text.WordWrap
                            maximumLineCount: page.descriptionExpanded ? 10000 : 3
                            elide: Text.ElideRight
                        }

                        Label {
                            visible: descriptionLabel.truncated || page.descriptionExpanded
                            text: page.descriptionExpanded ? "Show less" : "Show more"
                            textSize: Label.Small
                            font.bold: true
                            color: theme.palette.normal.backgroundSecondaryText
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: page.descriptionExpanded = !page.descriptionExpanded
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
                    visible: page.errorText !== "" || page.pb.errorText !== ""
                    text: page.errorText !== "" ? page.errorText : page.pb.errorText
                    wrapMode: Text.WordWrap
                    color: theme.palette.normal.negative
                }
            }
        }
    }

    Timer {
        interval: 3500
        running: page.fullscreen && page.controlsVisible && page.playing && !seekBar.dragging
        onTriggered: page.controlsVisible = false
    }
}
