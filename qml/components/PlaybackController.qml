import QtQuick 2.12
import QtMultimedia 5.12
import Lomiri.Components 1.3

Item {
    id: controller
    property var app
    property var py
    property var video: ({videoId: ""})
    property bool shortMode: false
    property int pageCount: 0
    property bool loading: false
    property string errorText: ""
    property var formats: []
    property string defaultUrl: ""
    property int qualityIndex: 0
    property real resumeAt: 0
    property int resumeAttempts: 0
    property bool historyRecorded: false
    property real lastSavedPosition: -1
    property real probeTime: 0
    property real probePosition: 0
    property int probeFailures: 0
    property bool fastSource: false
    property bool slowTried: false
    readonly property bool repeating: controller.app.autoRepeat || controller.shortMode
    property int session: 0
    property var speeds: [0.5, 0.75, 1, 1.25, 1.5, 2]
    readonly property bool active: controller.video.videoId !== ""
    readonly property bool localMedia: !!controller.video.localFile
    readonly property bool audioOnly: controller.video.localKind === "audio"
    property var engine: idle
    readonly property real duration: controller.engine.duration
    readonly property real position: controller.engine.position
    readonly property bool playing: controller.engine.playbackState === MediaPlayer.PlayingState
    signal toastRequested(string text)
    signal shortUnavailable(string videoId)

    MediaPlayer {
        id: idle
    }

    Playlist {
        id: loopList
        playbackMode: Playlist.CurrentItemInLoop
    }

    Component {
        id: engineComponent

        MediaPlayer {
            id: self
            audioRole: MediaPlayer.MusicRole

            onStatusChanged: {
                if (controller.engine !== self) {
                    return;
                }
                if (status === MediaPlayer.Loaded || status === MediaPlayer.Buffered) {
                    controller.applySpeed();
                } else if (status === MediaPlayer.EndOfMedia) {
                    controller.finished();
                }
            }

            onPlaybackStateChanged: {
                if (controller.engine !== self) {
                    return;
                }
                if (playbackState === MediaPlayer.PlayingState) {
                    controller.applySpeed();
                    controller.recordHistory();
                } else {
                    controller.saveProgress(false);
                }
            }

            onErrorChanged: {
                if (controller.engine !== self || error === MediaPlayer.NoError) {
                    return;
                }
                if (controller.fastSource && !controller.slowTried) {
                    controller.retrySlow();
                } else {
                    controller.errorText = "Player error: " + errorString;
                    if (controller.shortMode) {
                        controller.shortUnavailable(controller.video.videoId);
                    }
                }
            }
        }
    }

    VideoOutput {
        id: surface
        parent: controller
        anchors.fill: parent
        source: controller.engine
        fillMode: VideoOutput.PreserveAspectFit
        visible: controller.active && !controller.audioOnly && surface.parent !== controller
    }

    Loader {
        id: inhibitorLoader
        source: Qt.resolvedUrl("ScreenInhibitor.qml")
    }

    Binding {
        target: inhibitorLoader.item
        property: "keepAwake"
        value: controller.playing && Qt.application.active && (controller.pageCount > 0 || controller.shortMode) && !controller.audioOnly
        when: inhibitorLoader.item !== null
    }

    Connections {
        target: Qt.application
        onStateChanged: {
            if (Qt.application.state !== Qt.ApplicationActive) {
                controller.saveProgress(true);
            }
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: controller.playing && !controller.shortMode
        onTriggered: controller.saveProgress(false)
    }

    Timer {
        id: resumeTimer
        interval: 1200
        repeat: true
        running: controller.resumeAt > 0 && controller.playing
        onTriggered: controller.tryResume()
    }

    Timer {
        id: reapplyTimer
        interval: 400
        onTriggered: {
            controller.engine.playbackRate = controller.wantedRate();
            controller.probeTime = 0;
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: controller.playing && controller.wantedRate() !== 1
        onRunningChanged: controller.probeTime = 0
        onTriggered: controller.probeSpeed()
    }

    function attachSurface(slot) {
        if (slot) {
            surface.parent = slot;
        }
    }

    function detachSurface(slot) {
        if (surface.parent === slot) {
            surface.parent = controller;
        }
    }

    function detachAll() {
        surface.parent = controller;
    }

    function newEngine() {
        controller.engine = engineComponent.createObject(controller);
    }

    function dropEngine() {
        var old = controller.engine;
        if (old === idle) {
            return;
        }
        controller.engine = idle;
        old.stop();
        old.destroy();
    }

    function pageActive(value) {
        controller.pageCount = Math.max(0, controller.pageCount + (value ? 1 : -1));
    }

    function parseDuration(text) {
        if (!text) {
            return 0;
        }
        var parts = String(text).split(":");
        var seconds = 0;
        for (var i = 0; i < parts.length; i++) {
            seconds = seconds * 60 + Number(parts[i]);
        }
        return isNaN(seconds) ? 0 : seconds * 1000;
    }

    function knownDuration() {
        return controller.engine.duration > 0 ? controller.engine.duration : controller.parseDuration(controller.video.duration);
    }

    function meta() {
        return {
            title: controller.video.title || "",
            channel: controller.video.channel || "",
            channelId: controller.video.channelId || "",
            channelAvatar: controller.video.channelAvatar || "",
            thumbnail: controller.video.thumbnail || "",
            duration: controller.video.duration || ""
        };
    }

    function qualityLabels() {
        return ["Auto"].concat(controller.formats.map(function(format) {
            return format.height + "p";
        }));
    }

    function currentHeight() {
        return controller.qualityIndex === 0 || controller.formats.length === 0 ? 0 : controller.formats[controller.qualityIndex - 1].height;
    }

    function open(video, asShort) {
        var sameFile = (video.localFile || "") === (controller.video.localFile || "");
        if (controller.active && video.videoId === controller.video.videoId && sameFile) {
            controller.shortMode = !!asShort;
            return;
        }
        controller.stopSession();
        controller.session = controller.session + 1;
        var current = controller.session;
        controller.newEngine();
        controller.video = video;
        controller.shortMode = !!asShort;
        controller.loading = true;
        controller.errorText = "";
        controller.formats = [];
        controller.defaultUrl = "";
        controller.qualityIndex = 0;
        controller.resumeAt = 0;
        controller.resumeAttempts = 0;
        controller.historyRecorded = false;
        controller.lastSavedPosition = -1;
        controller.fastSource = false;
        controller.slowTried = false;
        controller.resetProbe();
        controller.py.call("backend.library_state", [video.videoId, ""], function(state) {
            if (current !== controller.session) {
                return;
            }
            if (!controller.shortMode) {
                controller.resumeAt = state.position;
            }
            controller.begin(current);
        });
    }

    function stopSession() {
        if (!controller.active) {
            return;
        }
        controller.saveProgress(true);
        controller.session = controller.session + 1;
        controller.dropEngine();
        controller.loading = false;
        controller.resumeAt = 0;
        controller.video = {videoId: ""};
    }

    function begin(current) {
        if (controller.localMedia) {
            controller.loading = false;
            controller.setMedia("file://" + controller.video.localFile);
            controller.engine.play();
            return;
        }
        if (!controller.video.title) {
            controller.loadDetails(current);
        }
        controller.resolve(current, false);
    }

    function loadDetails(current) {
        controller.app.request("video_info", [controller.video.videoId], function(reply) {
            if (current !== controller.session || reply.error || controller.video.title) {
                return;
            }
            controller.video = reply.video;
        });
    }

    function resolve(current, slow) {
        controller.app.request("resolve", [controller.video.videoId, !!slow, controller.shortMode], function(reply) {
            if (current !== controller.session) {
                return;
            }
            controller.loading = false;
            if (reply.error) {
                controller.errorText = reply.error;
                if (controller.shortMode) {
                    controller.shortUnavailable(controller.video.videoId);
                }
                return;
            }
            if (!controller.video.title && reply.title) {
                controller.video = {
                    videoId: controller.video.videoId,
                    title: reply.title,
                    channel: controller.video.channel || reply.channel || "",
                    channelId: controller.video.channelId || "",
                    channelAvatar: controller.video.channelAvatar || "",
                    thumbnail: controller.video.thumbnail || "",
                    duration: controller.video.duration || ""
                };
            }
            controller.fastSource = !!reply.fast;
            controller.formats = reply.formats || [];
            controller.defaultUrl = reply.url;
            controller.chooseInitialSource();
        });
    }

    function retrySlow() {
        controller.slowTried = true;
        controller.fastSource = false;
        controller.loading = true;
        if (controller.engine.position > 5000) {
            controller.resumeAt = controller.engine.position;
        }
        controller.dropEngine();
        controller.newEngine();
        console.log("[youtouch] fast stream failed, retrying with the full resolver");
        controller.resolve(controller.session, true);
    }

    function chooseInitialSource() {
        var wanted = controller.app.defaultQuality;
        var index = 0;
        if (wanted > 0) {
            for (var i = 0; i < controller.formats.length; i++) {
                if (controller.formats[i].height === wanted) {
                    index = i + 1;
                    break;
                }
            }
        }
        controller.qualityIndex = index;
        controller.setMedia(index === 0 ? controller.defaultUrl : controller.formats[index - 1].url);
        controller.applySpeed();
        controller.engine.play();
    }

    function chooseQuality(index) {
        controller.qualityIndex = index;
        controller.resumeAt = controller.engine.position;
        controller.resumeAttempts = 0;
        controller.setMedia(index === 0 ? controller.defaultUrl : controller.formats[index - 1].url);
        controller.engine.play();
    }

    function tryResume() {
        if (controller.resumeAt <= 0) {
            return;
        }
        if (controller.resumeAttempts > 0 && controller.engine.position >= controller.resumeAt - 20000) {
            controller.resumeAt = 0;
            return;
        }
        if (controller.resumeAttempts >= 3) {
            controller.resumeAt = 0;
            return;
        }
        if (controller.engine.seekable && controller.engine.duration > 0) {
            controller.resumeAttempts = controller.resumeAttempts + 1;
            controller.engine.seek(controller.resumeAt);
        }
    }

    function togglePlayback() {
        if (controller.engine.playbackState === MediaPlayer.PlayingState) {
            controller.engine.pause();
        } else {
            controller.engine.play();
        }
    }

    function skip(milliseconds) {
        if (controller.engine.duration <= 0) {
            return;
        }
        controller.engine.seek(Math.max(0, Math.min(controller.engine.duration, controller.engine.position + milliseconds)));
    }

    function wantedRate() {
        return controller.app.speedUnsupported ? 1 : controller.speeds[controller.app.speedIndex];
    }

    function resetProbe() {
        controller.probeTime = 0;
        controller.probeFailures = 0;
    }

    function applySpeed() {
        var rate = controller.wantedRate();
        if (controller.engine.playbackRate !== rate) {
            console.log("[youtouch] setting playback rate to " + rate);
            controller.engine.playbackRate = rate;
        }
    }

    function reapplySpeed() {
        console.log("[youtouch] reapplying playback rate");
        controller.engine.playbackRate = 1;
        reapplyTimer.restart();
    }

    function probeSpeed() {
        var rate = controller.wantedRate();
        var now = Date.now();
        var position = controller.engine.position;
        if (controller.probeTime > 0) {
            var wall = now - controller.probeTime;
            var media = position - controller.probePosition;
            if (wall > 2000 && media >= 0) {
                var ratio = media / wall;
                console.log("[youtouch] speed probe: wanted " + rate + ", measured " + ratio.toFixed(2));
                if (Math.abs(ratio - 1) < 0.15) {
                    controller.probeFailures = controller.probeFailures + 1;
                    if (controller.probeFailures === 1) {
                        controller.reapplySpeed();
                    } else {
                        controller.app.speedUnsupported = true;
                        controller.app.speedIndex = 2;
                        controller.engine.playbackRate = 1;
                        controller.toastRequested("The system media player does not support changing the speed");
                    }
                } else {
                    controller.probeFailures = 0;
                }
            }
        }
        controller.probeTime = now;
        controller.probePosition = position;
    }

    function chooseSpeed(index) {
        controller.app.speedIndex = index;
        controller.resetProbe();
        controller.applySpeed();
    }

    function recordHistory() {
        if (controller.historyRecorded || !controller.active) {
            return;
        }
        controller.historyRecorded = true;
        controller.py.call("backend.history_add", [controller.video.videoId, controller.meta()], function(reply) {});
    }

    function saveProgress(force) {
        if (!controller.active || controller.shortMode || controller.loading || controller.errorText !== "" || controller.resumeAt > 0) {
            return;
        }
        var position = controller.engine.position;
        var duration = controller.knownDuration();
        if (position < 5000) {
            return;
        }
        if (duration > 0 && position >= duration - 10000) {
            controller.lastSavedPosition = -1;
            controller.py.call("backend.progress_clear", [controller.video.videoId], function(reply) {});
            return;
        }
        if (!force && Math.abs(position - controller.lastSavedPosition) < 2000) {
            return;
        }
        controller.lastSavedPosition = position;
        controller.py.call("backend.progress_save", [controller.video.videoId, position, duration, controller.meta()], function(reply) {});
    }

    // With repeat on, the media goes through a one-item playlist in loop mode,
    // so media-hub repeats it by itself. The app is suspended with the screen
    // off, and only media-hub is awake to start the next round.
    function setMedia(url) {
        if (controller.repeating) {
            loopList.clear();
            loopList.addItem(url);
            controller.engine.playlist = loopList;
        } else {
            controller.engine.source = url;
        }
    }

    function finished() {
        controller.lastSavedPosition = -1;
        if (!controller.shortMode) {
            controller.py.call("backend.progress_clear", [controller.video.videoId], function(reply) {});
        }
        if (controller.repeating) {
            // Fallback when the end was reached anyway: reload the stream and play again.
            var url = controller.engine.source;
            controller.engine.stop();
            controller.engine.source = "";
            controller.engine.source = url;
            controller.engine.play();
        } else if (controller.pageCount === 0) {
            Qt.callLater(controller.stopSession);
        }
    }
}
