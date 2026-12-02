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
    property int speedIndex: 2
    property real resumeAt: 0
    property int rating: 0
    property bool subscribed: false
    property bool downloaded: false
    property string downloadState: ""
    property real downloadPercent: 0
    property var speeds: [0.5, 0.75, 1, 1.25, 1.5, 2]

    header: PageHeader {
        id: header
        title: "Player"
        visible: !page.fullscreen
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

    function chooseSpeed(index) {
        page.speedIndex = index;
        player.playbackRate = page.speeds[index];
    }

    function openSettings() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PlayerSettingsDialog.qml"), page, {
            qualityLabels: page.qualityLabels(),
            qualityIndex: page.qualityIndex,
            speedIndex: page.speedIndex
        });
        dialog.qualityChosen.connect(page.chooseQuality);
        dialog.speedChosen.connect(page.chooseSpeed);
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
        if (page.downloaded || page.downloadState === "downloading") {
            return;
        }
        var height = page.qualityIndex === 0 || page.formats.length === 0 ? 0 : page.formats[page.qualityIndex - 1].height;
        page.downloadState = "downloading";
        page.downloadPercent = 0;
        page.errorText = "";
        page.app.py.call("backend.download_start", [page.video.videoId, page.meta(), height], function(reply) {});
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
            } catch (error) {
                console.log("[youtouch] state reply dropped: " + error);
            }
        });
        if (page.video.localFile) {
            page.loading = false;
            page.downloaded = true;
            player.source = "file://" + page.video.localFile;
            player.play();
            return;
        }
        page.app.py.call("backend.resolve", [page.video.videoId], function(reply) {
            try {
                page.loading = false;
                if (reply.error) {
                    page.errorText = reply.error;
                    return;
                }
                page.formats = reply.formats || [];
                page.defaultUrl = reply.url;
                player.source = reply.url;
                player.play();
            } catch (error) {
                console.log("[youtouch] resolve reply dropped: " + error);
            }
        });
    }

    Component.onDestruction: {
        if (page.fullscreen && page.hostWindow) {
            page.hostWindow.visibility = page.previousVisibility;
        }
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
        contentHeight: column.height
        flickableDirection: Flickable.VerticalFlick
        interactive: !page.fullscreen
        clip: true

        Column {
            id: column
            width: scroller.width

            Rectangle {
                id: stage
                width: column.width
                height: page.fullscreen ? scroller.height : Math.min(width * 9 / 16, page.height * 0.8)
                color: "black"

                Video {
                    id: player
                    anchors.fill: parent
                    fillMode: VideoOutput.PreserveAspectFit

                    onStatusChanged: {
                        if ((status === MediaPlayer.Loaded || status === MediaPlayer.Buffered) && page.resumeAt > 0) {
                            player.seek(page.resumeAt);
                            page.resumeAt = 0;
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

                        ControlButton {
                            iconName: page.fullscreen ? "view-restore" : "view-fullscreen"
                            onClicked: page.setFullscreen(!page.fullscreen)
                        }
                    }
                }
            }

            Column {
                id: details
                width: column.width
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
                        iconSource: Qt.resolvedUrl("../../assets/icons/bell.svg")
                        color: page.subscribed ? theme.palette.normal.base : "#e62117"
                        enabled: !!page.video.channelId
                        onClicked: page.toggleSubscription()
                    }
                }

                Row {
                    width: details.width - units.gu(4)

                    ActionButton {
                        width: parent.width / 4
                        label: "Like"
                        iconSource: Qt.resolvedUrl("../../assets/icons/like.svg")
                        active: page.rating === 1
                        onClicked: page.rate(1)
                    }

                    ActionButton {
                        width: parent.width / 4
                        label: "Dislike"
                        iconSource: Qt.resolvedUrl("../../assets/icons/dislike.svg")
                        active: page.rating === -1
                        onClicked: page.rate(-1)
                    }

                    ActionButton {
                        width: parent.width / 4
                        label: page.downloaded ? "Saved" : (page.downloadState === "downloading" ? Math.round(page.downloadPercent) + "%" : "Download")
                        iconSource: Qt.resolvedUrl("../../assets/icons/download.svg")
                        active: page.downloaded || page.downloadState === "downloading"
                        onClicked: page.startDownload()
                    }

                    ActionButton {
                        width: parent.width / 4
                        label: "Settings"
                        iconName: "settings"
                        onClicked: page.openSettings()
                    }
                }

                Label {
                    width: details.width - units.gu(4)
                    visible: page.loading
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
