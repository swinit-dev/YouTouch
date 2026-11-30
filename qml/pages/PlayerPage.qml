import QtQuick 2.12
import QtQuick.Layouts 1.3
import QtQuick.Window 2.2
import QtMultimedia 5.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var py
    property string videoId
    property string videoTitle
    property string channel: ""
    property string errorText: ""
    property bool loading: true
    property bool fullscreen: false
    property bool controlsVisible: true
    property var hostWindow: null
    property int previousVisibility: Window.AutomaticVisibility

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

    Component.onCompleted: {
        page.hostWindow = Window.window;
        py.call("backend.resolve", [videoId], function(reply) {
            try {
                page.loading = false;
                if (reply.error) {
                    page.errorText = reply.error;
                    return;
                }
                page.channel = reply.channel;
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

    Rectangle {
        id: stage
        color: "black"
        anchors {
            top: page.fullscreen ? page.top : header.bottom
            left: parent.left
            right: parent.right
        }
        height: page.fullscreen ? page.height : width * 9 / 16

        Video {
            id: player
            anchors.fill: parent
            fillMode: VideoOutput.PreserveAspectFit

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

    Timer {
        interval: 3500
        running: page.fullscreen && page.controlsVisible && player.playbackState === MediaPlayer.PlayingState && !seekBar.dragging
        onTriggered: page.controlsVisible = false
    }

    Column {
        visible: !page.fullscreen
        anchors {
            top: stage.bottom
            left: parent.left
            right: parent.right
            margins: units.gu(2)
        }
        spacing: units.gu(1)

        Label {
            width: parent.width
            text: page.videoTitle
            wrapMode: Text.WordWrap
            textSize: Label.Large
        }

        Label {
            width: parent.width
            text: page.channel
            color: theme.palette.normal.backgroundSecondaryText
        }

        Label {
            width: parent.width
            visible: page.loading
            text: "Loading stream, the first time can take a while..."
            wrapMode: Text.WordWrap
        }

        Label {
            width: parent.width
            visible: page.errorText !== ""
            text: page.errorText
            wrapMode: Text.WordWrap
            color: theme.palette.normal.negative
        }
    }
}
