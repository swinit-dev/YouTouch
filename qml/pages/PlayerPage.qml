import QtQuick 2.12
import QtMultimedia 5.12
import Lomiri.Components 1.3

Page {
    id: page
    property var py
    property string videoId
    property string videoTitle
    property string channel: ""
    property string errorText: ""
    property bool loading: true

    header: PageHeader {
        id: header
        title: "Player"
    }

    Component.onCompleted: {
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

    Component.onDestruction: player.stop()

    function statusName(value) {
        var names = ["NoMedia", "Loading", "Loaded", "Buffering", "Stalled", "Buffered", "EndOfMedia", "InvalidMedia", "Unknown"];
        return names[value] !== undefined ? names[value] : String(value);
    }

    Video {
        id: player
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
        }
        height: width * 9 / 16
        fillMode: VideoOutput.PreserveAspectFit

        onStatusChanged: console.log("[youtouch] player status " + page.statusName(status))
        onPlaybackStateChanged: console.log("[youtouch] player state " + playbackState)
        onErrorChanged: {
            console.log("[youtouch] player error " + error + " " + errorString);
            if (error !== MediaPlayer.NoError) {
                page.errorText = "Player error: " + errorString;
            }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: {
                if (player.playbackState === MediaPlayer.PlayingState) {
                    player.pause();
                } else {
                    player.play();
                }
            }
        }
    }

    Slider {
        id: seek
        anchors {
            top: player.bottom
            left: parent.left
            right: parent.right
            margins: units.gu(1)
        }
        minimumValue: 0
        maximumValue: Math.max(player.duration, 1)
        live: false
        enabled: player.seekable
        onPressedChanged: {
            if (!pressed) {
                player.seek(value);
            }
        }
    }

    Binding {
        target: seek
        property: "value"
        value: player.position
        when: !seek.pressed
    }

    Column {
        anchors {
            top: seek.bottom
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
            text: "Player status: " + page.statusName(player.status)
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
        }
    }

    ActivityIndicator {
        anchors.centerIn: player
        running: page.loading
    }
}
