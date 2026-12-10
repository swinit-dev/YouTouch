import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Item {
    id: tab
    property var app
    property bool active: false
    property bool interrupted: false
    property int feedJob: 0
    property int moreJob: 0
    property bool busy: false
    property bool refreshing: false
    property bool loadingMore: false
    property string errorText: ""
    property string nextToken: ""
    property int selected: -1
    property int requestCounter: 0
    property var seen: ({})
    property var chips: []
    readonly property bool feedOn: !tab.app.feedDisabled

    function focusSearch() {
        if (searchLoader.item) {
            searchLoader.item.focusField();
        }
    }

    function startFeed() {
        if (!tab.feedOn) {
            return;
        }
        tab.buildChips();
        tab.loadChip(0, false);
    }

    ListModel {
        id: results
    }

    function buildChips() {
        var first = [];
        var rest = [];
        tab.app.categories.forEach(function(category) {
            if (tab.app.interests.indexOf(category.label) >= 0) {
                first.push(category);
            } else {
                rest.push(category);
            }
        });
        tab.chips = [{label: "For you", query: ""}].concat(first, rest);
    }

    function append(items) {
        var seen = tab.seen;
        for (var i = 0; i < items.length; i++) {
            if (seen[items[i].videoId]) {
                continue;
            }
            seen[items[i].videoId] = true;
            results.append(items[i]);
        }
        tab.seen = seen;
    }

    function refresh() {
        if (tab.selected < 0 || tab.busy) {
            tab.refreshing = false;
            return;
        }
        tab.refreshing = true;
        tab.loadChip(tab.selected, true);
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

    function loadChip(index, soft) {
        tab.app.cancelRequest(tab.feedJob);
        tab.app.cancelRequest(tab.moreJob);
        tab.moreJob = 0;
        tab.loadingMore = false;
        tab.interrupted = false;
        tab.selected = index;
        tab.busy = true;
        tab.errorText = "";
        tab.requestCounter = tab.requestCounter + 1;
        var current = tab.requestCounter;
        if (!soft) {
            tab.nextToken = "";
            tab.seen = ({});
            results.clear();
        }
        tab.feedJob = tab.app.request("feed", [tab.chips[index].query], function(reply) {
            if (current !== tab.requestCounter) {
                return;
            }
            tab.feedJob = 0;
            tab.busy = false;
            tab.refreshing = false;
            if (reply.error) {
                if (!soft) {
                    tab.errorText = reply.error;
                }
                return;
            }
            if (soft) {
                tab.seen = ({});
                results.clear();
            }
            tab.append(reply.items);
            tab.nextToken = reply.next;
        });
    }

    function loadMore() {
        if (tab.loadingMore || tab.busy || tab.nextToken === "") {
            return;
        }
        tab.loadingMore = true;
        var current = tab.requestCounter;
        var scoped = tab.selected > 0 && tab.chips[tab.selected].query !== "";
        tab.moreJob = tab.app.request("feed_more", [tab.nextToken, scoped], function(reply) {
            if (current !== tab.requestCounter) {
                return;
            }
            tab.moreJob = 0;
            tab.loadingMore = false;
            if (reply.error) {
                tab.nextToken = "";
                return;
            }
            tab.append(reply.items);
            tab.nextToken = reply.next;
            if (reply.items.length === 0) {
                tab.loadMore();
            }
        });
    }

    onActiveChanged: {
        if (!tab.feedOn) {
            return;
        }
        if (!tab.active) {
            tab.interrupted = tab.busy;
            tab.cancelLoading();
        } else if (tab.interrupted) {
            tab.interrupted = false;
            tab.loadChip(tab.selected, results.count > 0);
        }
    }

    Connections {
        target: tab.app
        onInterestsChanged: tab.startFeed()
        onDataReplaced: tab.startFeed()
        onFeedDisabledChanged: {
            if (tab.app.feedDisabled) {
                tab.cancelLoading();
                tab.errorText = "";
                results.clear();
            } else {
                tab.startFeed();
            }
        }
    }

    Component.onCompleted: tab.startFeed()

    Loader {
        id: searchLoader
        anchors.fill: parent
        active: !tab.feedOn
        sourceComponent: SearchView {
            app: tab.app
        }
    }

    ListView {
        id: chipList
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: units.gu(6)
        visible: tab.feedOn
        orientation: ListView.Horizontal
        spacing: units.gu(1)
        leftMargin: units.gu(1)
        rightMargin: units.gu(1)
        clip: true
        model: tab.chips

        delegate: Item {
            width: chipLabel.width + units.gu(3)
            height: chipList.height

            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: units.gu(4)
                radius: height / 2
                color: index === tab.selected ? "#e62117" : theme.palette.normal.base

                Label {
                    id: chipLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: index === tab.selected ? "white" : theme.palette.normal.baseText
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: tab.loadChip(index)
            }
        }
    }

    VideoListView {
        anchors {
            top: chipList.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: tab.feedOn
        app: tab.app
        model: results
        loadingMore: tab.loadingMore
        refreshing: tab.refreshing
        onEndReached: tab.loadMore()
        onRefreshRequested: tab.refresh()
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: tab.busy && tab.feedOn && !tab.refreshing
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: tab.errorText !== "" && tab.feedOn
        text: tab.errorText
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
