import QtQuick 2.12
import QtMultimedia 5.12
import Lomiri.Components 1.3

Rectangle {
    id: mini
    property var app
    property var playback
    readonly property bool shown: mini.playback.active && mini.playback.pageCount === 0 && !mini.playback.shortMode

    width: units.gu(26)
    height: Math.round(width * 9 / 16)
    radius: units.gu(0.8)
    color: "black"
    clip: true
    visible: mini.shown
    z: 20

    Image {
        anchors.fill: parent
        visible: mini.playback.audioOnly
        source: mini.playback.video.thumbnail || ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }

    Item {
        id: miniSlot
        anchors.fill: parent
    }

    onShownChanged: {
        if (mini.shown) {
            mini.playback.attachSurface(miniSlot);
        } else {
            mini.playback.detachSurface(miniSlot);
        }
    }

    Component.onCompleted: {
        if (mini.shown) {
            mini.playback.attachSurface(miniSlot);
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: mini.app.openVideo(mini.playback.video)
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: mini.shown && mini.playback.loading
        visible: running
    }

    Rectangle {
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: units.gu(4.5)
        color: "#99000000"

        AbstractButton {
            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            width: units.gu(5)
            height: parent.height
            onClicked: mini.playback.togglePlayback()

            Icon {
                anchors.centerIn: parent
                width: units.gu(2.6)
                height: width
                name: mini.playback.playing ? "media-playback-pause" : "media-playback-start"
                color: "white"
            }
        }

        AbstractButton {
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            width: units.gu(5)
            height: parent.height
            onClicked: mini.playback.stopSession()

            Icon {
                anchors.centerIn: parent
                width: units.gu(2.4)
                height: width
                name: "close"
                color: "white"
            }
        }
    }

    Rectangle {
        anchors {
            left: parent.left
            bottom: parent.bottom
        }
        height: units.dp(3)
        width: mini.playback.duration > 0 ? parent.width * Math.min(1, mini.playback.position / mini.playback.duration) : 0
        color: "#e62117"
    }
}
