import QtQuick 2.12
import QtMultimedia 5.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import "../components"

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
    property string pendingStart: ""
    property bool pinned: false
    property var infoCache: ({})
    property int rating: 0
    property bool subscribed: false
    readonly property string currentId: list.currentIndex >= 0 && list.currentIndex < shorts.count ? shorts.get(list.currentIndex).videoId : ""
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
        tab.refreshState(item.videoId, item.channelId);
        if (item.channelId === "") {
            tab.loadInfo(item.videoId);
        }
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

    function emptyItem(videoId) {
        return {
            videoId: videoId,
            title: "",
            channel: "",
            channelId: "",
            channelAvatar: "",
            duration: "",
            thumbnail: "https://i.ytimg.com/vi/" + videoId + "/hqdefault.jpg",
            meta: "",
            published: "",
            file: "",
            kind: ""
        };
    }

    function indexOfVideo(videoId) {
        for (var i = 0; i < shorts.count; i++) {
            if (shorts.get(i).videoId === videoId) {
                return i;
            }
        }
        return -1;
    }

    function loadInfo(videoId) {
        tab.app.request("video_info", [videoId], function(reply) {
            if (reply.error || !reply.video) {
                return;
            }
            var cache = tab.infoCache;
            cache[videoId] = reply.video;
            tab.infoCache = cache;
            var index = tab.indexOfVideo(videoId);
            if (index < 0) {
                return;
            }
            var item = shorts.get(index);
            if (item.title === "") {
                shorts.setProperty(index, "title", reply.video.title);
            }
            shorts.setProperty(index, "channel", reply.video.channel);
            shorts.setProperty(index, "channelId", reply.video.channelId);
            shorts.setProperty(index, "channelAvatar", reply.video.channelAvatar);
            if (tab.currentId === videoId) {
                tab.refreshState(videoId, reply.video.channelId);
            }
        });
    }

    function refreshState(videoId, channelId) {
        tab.rating = 0;
        tab.subscribed = false;
        tab.app.py.call("backend.library_state", [videoId, channelId || ""], function(state) {
            try {
                if (tab.currentId === videoId) {
                    tab.rating = state.rating;
                    tab.subscribed = state.subscribed;
                }
            } catch (error) {
                console.log("[youtouch] short state dropped: " + error);
            }
        });
    }

    function currentMeta() {
        var item = shorts.get(list.currentIndex);
        return {
            title: item.title,
            channel: item.channel,
            channelId: item.channelId,
            channelAvatar: item.channelAvatar,
            thumbnail: item.thumbnail,
            duration: item.duration
        };
    }

    function rate(value) {
        if (tab.currentId === "") {
            return;
        }
        var videoId = tab.currentId;
        var target = tab.rating === value ? 0 : value;
        tab.app.py.call("backend.rate", [videoId, target, tab.currentMeta()], function(reply) {
            try {
                tab.app.libraryChanged();
                if (reply.rating === -1) {
                    tab.skip(videoId);
                } else if (tab.currentId === videoId) {
                    tab.rating = reply.rating;
                }
            } catch (error) {
                console.log("[youtouch] short rate dropped: " + error);
            }
        });
    }

    function toggleSubscription() {
        var item = shorts.get(list.currentIndex);
        if (!item || item.channelId === "") {
            toast.show("Channel not loaded yet");
            return;
        }
        var videoId = item.videoId;
        tab.app.py.call("backend.toggle_subscription", [item.channelId, item.channel, item.channelAvatar], function(reply) {
            try {
                if (tab.currentId === videoId) {
                    tab.subscribed = reply.subscribed;
                }
                tab.app.libraryChanged();
            } catch (error) {
                console.log("[youtouch] short subscribe dropped: " + error);
            }
        });
    }

    function shortUrl() {
        return "https://www.youtube.com/shorts/" + tab.currentId;
    }

    function copyLink() {
        clipboardHelper.text = tab.shortUrl();
        clipboardHelper.selectAll();
        clipboardHelper.copy();
        toast.show("Link copied");
    }

    function shareLink() {
        tab.app.stack.push(Qt.resolvedUrl("ShareLinkPage.qml"), {app: tab.app, link: tab.shortUrl()});
    }

    function openShare() {
        if (tab.currentId === "") {
            return;
        }
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/ShareDialog.qml"), tab, {});
        dialog.copyRequested.connect(tab.copyLink);
        dialog.shareRequested.connect(tab.shareLink);
    }

    function openChannel() {
        var item = shorts.get(list.currentIndex);
        if (item && item.channelId !== "") {
            tab.app.openChannel({channelId: item.channelId, name: item.channel, avatar: item.channelAvatar});
        }
    }

    function showDescription(dialog, info) {
        try {
            var parts = [];
            if (info.viewsText) {
                parts.push(info.viewsText);
            }
            if (info.publishedText) {
                parts.push(info.publishedText);
            }
            dialog.stats = parts.join("  ·  ");
            dialog.body = (info.description || "").trim() || "This Short has no description.";
        } catch (error) {
            console.log("[youtouch] description dialog closed: " + error);
        }
    }

    function openDescription() {
        if (tab.currentId === "") {
            return;
        }
        var videoId = tab.currentId;
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/DescriptionDialog.qml"), tab, {
            heading: shorts.get(list.currentIndex).title,
            body: "Loading..."
        });
        var cached = tab.infoCache[videoId];
        if (cached && cached.description !== undefined) {
            tab.showDescription(dialog, cached);
            return;
        }
        tab.app.request("video_info", [videoId], function(reply) {
            if (reply.error || !reply.video) {
                try {
                    dialog.body = "Could not load the description.";
                } catch (error) {
                    console.log("[youtouch] description dialog closed: " + error);
                }
                return;
            }
            var cache = tab.infoCache;
            cache[videoId] = reply.video;
            tab.infoCache = cache;
            tab.showDescription(dialog, reply.video);
        });
    }

    function startWith(videoId) {
        tab.pendingStart = videoId;
        if (tab.active) {
            tab.consumeStart();
        }
    }

    function consumeStart() {
        var videoId = tab.pendingStart;
        tab.pendingStart = "";
        if (videoId === "") {
            return;
        }
        var seen = tab.seen;
        tab.skipping = true;
        var existing = tab.indexOfVideo(videoId);
        var kept = existing >= 0 ? shorts.get(existing) : null;
        var entry = kept ? {
            videoId: kept.videoId, title: kept.title, channel: kept.channel, channelId: kept.channelId,
            channelAvatar: kept.channelAvatar, duration: kept.duration, thumbnail: kept.thumbnail,
            meta: kept.meta, published: kept.published, file: kept.file, kind: kept.kind
        } : tab.emptyItem(videoId);
        if (existing >= 0) {
            shorts.remove(existing);
        }
        shorts.insert(0, entry);
        seen[videoId] = true;
        tab.seen = seen;
        tab.pinned = true;
        tab.errorText = "";
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        tab.skipping = false;
        tab.play(0);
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
            if (tab.pinned) {
                tab.append(reply.items);
                tab.nextToken = reply.next;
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
            var started = tab.pendingStart !== "";
            if (started) {
                tab.consumeStart();
            }
            if (!tab.loaded) {
                tab.load();
            } else if (!started) {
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
                visible: card.current
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: units.gu(1.5)
                }
                width: units.gu(5)
                height: width
                radius: width / 2
                color: "#80000000"

                Icon {
                    anchors.centerIn: parent
                    width: units.gu(3)
                    height: width
                    name: "info"
                    color: "white"
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: tab.openDescription()
                }
            }

            Column {
                id: sideActions
                visible: card.current
                anchors {
                    right: parent.right
                    rightMargin: units.gu(1)
                    bottom: infoBar.top
                    bottomMargin: units.gu(1)
                }
                spacing: units.gu(0.5)

                ShortAction {
                    label: "Like"
                    iconName: "thumb-up"
                    active: tab.rating === 1
                    onClicked: tab.rate(1)
                }

                ShortAction {
                    label: "Dislike"
                    iconName: "thumb-down"
                    active: tab.rating === -1
                    onClicked: tab.rate(-1)
                }

                ShortAction {
                    label: "Share"
                    iconName: "share"
                    onClicked: tab.openShare()
                }
            }

            Rectangle {
                id: infoBar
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
                    spacing: units.gu(1)

                    Row {
                        width: parent.width
                        spacing: units.gu(1.5)
                        visible: model.channel !== ""

                        AvatarShape {
                            id: channelAvatar
                            width: units.gu(4.5)
                            height: width
                            imageSource: model.channelAvatar

                            MouseArea {
                                anchors.fill: parent
                                onClicked: tab.openChannel()
                            }
                        }

                        Label {
                            width: parent.width - channelAvatar.width - subscribeButton.width - units.gu(3)
                            anchors.verticalCenter: parent.verticalCenter
                            text: model.channel
                            color: "white"
                            font.bold: true
                            elide: Text.ElideRight

                            MouseArea {
                                anchors.fill: parent
                                onClicked: tab.openChannel()
                            }
                        }

                        Rectangle {
                            id: subscribeButton
                            anchors.verticalCenter: parent.verticalCenter
                            width: subscribeLabel.width + units.gu(3)
                            height: units.gu(4)
                            radius: height / 2
                            color: tab.subscribed ? "#40ffffff" : "white"

                            Label {
                                id: subscribeLabel
                                anchors.centerIn: parent
                                text: tab.subscribed ? "Subscribed" : "Subscribe"
                                textSize: Label.Small
                                color: tab.subscribed ? "white" : "black"
                            }

                            MouseArea {
                                anchors.fill: parent
                                onClicked: tab.toggleSubscription()
                            }
                        }
                    }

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
        visible: (tab.errorText !== "" && shorts.count === 0) || (tab.loaded && !tab.busy && shorts.count === 0)
        text: tab.errorText !== "" ? tab.errorText : "No Shorts found."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }

    Toast {
        id: toast
    }

    TextEdit {
        id: clipboardHelper
        visible: false
    }
}
