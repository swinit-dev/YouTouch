import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Item {
    id: tab
    property var app
    property bool active: false
    property bool dirty: true
    property int feedJob: 0
    property int moreJob: 0
    property bool busy: false
    property bool refreshing: false
    property bool loadingMore: false
    property bool hasMore: false
    property int requestCounter: 0
    property string errorText: ""

    ListModel {
        id: results
    }

    ListModel {
        id: channels
    }

    function loadMore() {
        if (tab.loadingMore || tab.busy || !tab.hasMore) {
            return;
        }
        tab.loadingMore = true;
        var current = tab.requestCounter;
        tab.moreJob = tab.app.request("subscriptions_more", [], function(reply) {
            if (current !== tab.requestCounter) {
                return;
            }
            tab.moreJob = 0;
            tab.loadingMore = false;
            for (var i = 0; i < reply.items.length; i++) {
                results.append(reply.items[i]);
            }
            tab.hasMore = reply.more;
        });
    }

    function cancelLoading() {
        tab.app.cancelRequest(tab.feedJob);
        tab.app.cancelRequest(tab.moreJob);
        tab.feedJob = 0;
        tab.moreJob = 0;
        tab.requestCounter = tab.requestCounter + 1;
        tab.busy = false;
        tab.refreshing = false;
        tab.loadingMore = false;
    }

    function reload() {
        tab.app.cancelRequest(tab.feedJob);
        tab.app.cancelRequest(tab.moreJob);
        tab.moreJob = 0;
        tab.dirty = false;
        tab.busy = true;
        tab.loadingMore = false;
        tab.hasMore = false;
        tab.errorText = "";
        tab.requestCounter = tab.requestCounter + 1;
        var current = tab.requestCounter;
        tab.feedJob = tab.app.request("subscriptions_feed", [], function(reply) {
            if (current !== tab.requestCounter) {
                return;
            }
            tab.feedJob = 0;
            tab.busy = false;
            tab.refreshing = false;
            results.clear();
            channels.clear();
            if (reply.error) {
                tab.errorText = reply.error;
                return;
            }
            for (var i = 0; i < reply.channels.length; i++) {
                channels.append(reply.channels[i]);
            }
            for (var j = 0; j < reply.items.length; j++) {
                results.append(reply.items[j]);
            }
            tab.hasMore = reply.more;
        });
    }

    onActiveChanged: {
        if (tab.active) {
            if (tab.dirty) {
                tab.reload();
            }
        } else if (tab.busy || tab.loadingMore) {
            tab.dirty = true;
            tab.cancelLoading();
        }
    }

    Connections {
        target: tab.app
        onLibraryChanged: {
            tab.dirty = true;
            if (tab.active) {
                tab.reload();
            }
        }
    }

    ListView {
        id: channelList
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: channels.count > 0 ? units.gu(12) : 0
        visible: channels.count > 0
        orientation: ListView.Horizontal
        spacing: units.gu(1)
        leftMargin: units.gu(1)
        rightMargin: units.gu(1)
        clip: true
        model: channels

        delegate: Item {
            width: units.gu(10)
            height: channelList.height

            Column {
                anchors.centerIn: parent
                spacing: units.gu(0.5)

                AvatarShape {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: units.gu(7)
                    height: units.gu(7)
                    imageSource: model.avatar
                }

                Label {
                    width: units.gu(9.5)
                    text: model.name
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                    textSize: Label.Small
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: tab.app.openChannel({
                    channelId: model.channelId,
                    name: model.name,
                    avatar: model.avatar
                })
            }
        }
    }

    VideoListView {
        anchors {
            top: channelList.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        app: tab.app
        model: results
        loadingMore: tab.loadingMore
        refreshing: tab.refreshing
        onEndReached: tab.loadMore()
        onRefreshRequested: {
            tab.refreshing = true;
            tab.reload();
        }
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: tab.busy && !tab.refreshing
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: !tab.busy && channels.count === 0
        text: tab.errorText !== "" ? tab.errorText : "No subscriptions yet. Open a channel and tap Subscribe."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
