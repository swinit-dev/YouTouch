import QtQuick 2.12
import QtMultimedia 5.12
import Lomiri.Components 1.3

Item {
    id: tab
    property var app
    property bool active: false
    property bool loaded: false
    property bool busy: false
    property bool loadingMore: false
    property int feedJob: 0
    property int moreJob: 0
    property string nextToken: ""
    property string errorText: ""
    property bool skipping: false
    property bool waitingNext: false
    property var seen: ({})
    readonly property var pb: tab.app.playback

    readonly property int prefetchAhead: 2

    ListModel {
        id: shorts
    }

    Connections {
        target: tab.pb
        onShortUnavailable: tab.skip(videoId)
    }

    function append(items) {
        var seen = tab.seen;
        var added = 0;
        for (var i = 0; i < items.length; i++) {
            if (seen[items[i].videoId]) {
                continue;
            }
            seen[items[i].videoId] = true;
            shorts.append(items[i]);
            added = added + 1;
        }
        tab.seen = seen;
        return added;
    }

    function play(index) {
        if (!tab.active || index < 0 || index >= shorts.count) {
            return;
        }
        var item = shorts.get(index);
        tab.pb.open({
            videoId: item.videoId,
            title: item.title,
            channel: item.channel,
            channelId: item.channelId,
            channelAvatar: item.channelAvatar,
            thumbnail: item.thumbnail,
            duration: item.duration
        }, true);
        for (var ahead = 1; ahead <= prefetchAhead; ahead++) {
            if (index + ahead < shorts.count) {
                tab.app.prefetch(shorts.get(index + ahead).videoId, true);
            }
        }
        if (index >= shorts.count - 3) {
            tab.loadMore();
        }
    }

    function skip(videoId) {
        var index = list.currentIndex;
        if (!tab.active || index < 0 || index >= shorts.count || shorts.get(index).videoId !== videoId) {
            return;
        }
        tab.skipping = true;
        shorts.remove(index);
        tab.skipping = false;
        if (index < shorts.count) {
            tab.play(index);
        } else if (tab.nextToken !== "") {
            tab.waitingNext = true;
            tab.loadMore();
        } else {
            tab.errorText = "No more Shorts to show.";
        }
    }

    function cancelLoading() {
        tab.app.cancelRequest(tab.feedJob);
        tab.app.cancelRequest(tab.moreJob);
        tab.feedJob = 0;
        tab.moreJob = 0;
        tab.busy = false;
        tab.loadingMore = false;
    }

    function load() {
        tab.app.cancelRequest(tab.feedJob);
        tab.busy = true;
        tab.errorText = "";
        tab.feedJob = tab.app.request("shorts_feed", [], function(reply) {
            tab.feedJob = 0;
            tab.busy = false;
            tab.loaded = true;
            if (reply.error) {
                tab.errorText = reply.error;
                return;
            }
            tab.pb.detachAll();
            shorts.clear();
            tab.seen = ({});
            tab.append(reply.items);
            tab.nextToken = reply.next;
            list.currentIndex = 0;
            tab.play(0);
        });
    }

    function loadMore() {
        if (tab.loadingMore || tab.busy || tab.nextToken === "") {
            return;
        }
        tab.loadingMore = true;
        tab.moreJob = tab.app.request("shorts_more", [tab.nextToken], function(reply) {
            tab.moreJob = 0;
            tab.loadingMore = false;
            if (reply.error) {
                tab.nextToken = "";
                return;
            }
            var added = tab.append(reply.items);
            tab.nextToken = reply.next;
            if (tab.waitingNext && added > 0) {
                tab.waitingNext = false;
                list.currentIndex = shorts.count - added;
                tab.play(list.currentIndex);
            }
        });
    }

    onActiveChanged: {
        if (tab.active) {
            if (!tab.loaded) {
                tab.load();
            } else {
                tab.play(list.currentIndex);
            }
        } else {
            tab.cancelLoading();
            if (tab.pb.shortMode) {
                tab.pb.detachAll();
                tab.pb.stopSession();
            }
        }
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        orientation: ListView.Vertical
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        highlightMoveDuration: 250
        cacheBuffer: 0
        model: shorts
        onCurrentIndexChanged: {
            if (!tab.skipping) {
                tab.play(currentIndex);
            }
        }

        delegate: Item {
            id: card
            width: list.width
            height: list.height
            readonly property bool current: ListView.isCurrentItem
            readonly property bool mine: card.current && tab.pb.active && tab.pb.video.videoId === model.videoId
            readonly property bool started: card.mine && tab.pb.position > 0

            Rectangle {
                anchors.fill: parent
                color: "black"
            }

            Image {
                anchors.fill: parent
                visible: !card.started
                source: model.thumbnail
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }

            Item {
                id: videoSlot
                anchors.fill: parent
            }

            onMineChanged: {
                if (card.mine) {
                    tab.pb.attachSurface(videoSlot);
                } else {
                    tab.pb.detachSurface(videoSlot);
                }
            }

            Component.onDestruction: tab.pb.detachSurface(videoSlot)

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    if (card.mine) {
                        tab.pb.togglePlayback();
                    }
                }
            }

            ActivityIndicator {
                anchors.centerIn: parent
                running: card.mine && tab.pb.loading
                visible: running
            }

            Icon {
                anchors.centerIn: parent
                width: units.gu(8)
                height: width
                name: "media-playback-start"
                color: "white"
                opacity: 0.8
                visible: card.started && !tab.pb.playing
            }

            Rectangle {
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: infoColumn.height + units.gu(3)
                color: "#80000000"

                Column {
                    id: infoColumn
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: units.gu(2)
                    }
                    spacing: units.gu(0.5)

                    Label {
                        width: parent.width
                        text: model.title
                        color: "white"
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        text: model.meta
                        visible: text !== ""
                        color: "#cccccc"
                        textSize: Label.Small
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: tab.busy
        visible: running
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: tab.errorText !== "" || (tab.loaded && !tab.busy && shorts.count === 0)
        text: tab.errorText !== "" ? tab.errorText : "No Shorts found."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
