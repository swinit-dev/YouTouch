import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Item {
    id: tab
    property var app
    property bool busy: false
    property bool loadingMore: false
    property string errorText: ""
    property string nextToken: ""
    property int selected: -1
    property int requestCounter: 0
    property var seen: ({})
    property var chips: []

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

    function loadChip(index) {
        tab.selected = index;
        tab.busy = true;
        tab.errorText = "";
        tab.nextToken = "";
        tab.seen = ({});
        tab.requestCounter = tab.requestCounter + 1;
        var current = tab.requestCounter;
        results.clear();
        tab.app.py.call("backend.feed", [tab.chips[index].query], function(reply) {
            if (current !== tab.requestCounter) {
                return;
            }
            tab.busy = false;
            if (reply.error) {
                tab.errorText = reply.error;
                return;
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
        tab.app.py.call("backend.feed_more", [tab.nextToken], function(reply) {
            if (current !== tab.requestCounter) {
                return;
            }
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

    Connections {
        target: tab.app
        onInterestsChanged: {
            tab.buildChips();
            tab.loadChip(0);
        }
        onDataReplaced: {
            tab.buildChips();
            tab.loadChip(0);
        }
    }

    Component.onCompleted: {
        tab.buildChips();
        tab.loadChip(0);
    }

    ListView {
        id: chipList
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: units.gu(6)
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
        app: tab.app
        model: results
        loadingMore: tab.loadingMore
        onEndReached: tab.loadMore()
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: tab.busy
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: tab.errorText !== ""
        text: tab.errorText
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
