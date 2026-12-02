import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var app
    property string kind: "video"
    property bool busy: false
    property bool loadingMore: false
    property string errorText: ""
    property string nextToken: ""
    property string lastQuery: ""
    property int requestCounter: 0
    property var seen: ({})

    header: PageHeader {
        id: header
        title: "Search"
    }

    ListModel {
        id: videoResults
    }

    ListModel {
        id: channelResults
    }

    function append(items, kind) {
        var model = kind === "channel" ? channelResults : videoResults;
        var seen = page.seen;
        for (var i = 0; i < items.length; i++) {
            var key = kind === "channel" ? items[i].channelId : items[i].videoId;
            if (seen[key]) {
                continue;
            }
            seen[key] = true;
            model.append(items[i]);
        }
        page.seen = seen;
    }

    function start() {
        if (page.lastQuery === "") {
            return;
        }
        page.busy = true;
        page.errorText = "";
        page.nextToken = "";
        page.seen = ({});
        page.requestCounter = page.requestCounter + 1;
        var current = page.requestCounter;
        var kind = page.kind;
        videoResults.clear();
        channelResults.clear();
        page.app.py.call("backend.search", [page.lastQuery, kind], function(reply) {
            if (current !== page.requestCounter) {
                return;
            }
            page.busy = false;
            if (reply.error) {
                page.errorText = reply.error;
                return;
            }
            page.append(reply.items, kind);
            page.nextToken = reply.next;
        });
    }

    function runSearch(text) {
        var trimmed = text.trim();
        if (trimmed === "") {
            return;
        }
        page.lastQuery = trimmed;
        page.start();
    }

    function setKind(kind) {
        if (kind === page.kind) {
            return;
        }
        page.kind = kind;
        page.start();
    }

    function loadMore() {
        if (page.loadingMore || page.busy || page.nextToken === "") {
            return;
        }
        page.loadingMore = true;
        var current = page.requestCounter;
        var kind = page.kind;
        page.app.py.call("backend.search_more", [page.nextToken, kind], function(reply) {
            if (current !== page.requestCounter) {
                return;
            }
            page.loadingMore = false;
            if (reply.error) {
                page.nextToken = "";
                return;
            }
            page.append(reply.items, kind);
            page.nextToken = reply.next;
        });
    }

    Component.onCompleted: searchField.forceActiveFocus()

    TextField {
        id: searchField
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            margins: units.gu(1)
        }
        placeholderText: "Search YouTube"
        inputMethodHints: Qt.ImhNoPredictiveText
        onAccepted: page.runSearch(text)
    }

    Row {
        id: kinds
        anchors {
            top: searchField.bottom
            topMargin: units.gu(1)
            left: parent.left
            leftMargin: units.gu(1)
        }
        height: units.gu(4)
        spacing: units.gu(1)

        Repeater {
            model: [{label: "Videos", kind: "video"}, {label: "Channels", kind: "channel"}]

            delegate: Rectangle {
                property bool chosen: page.kind === modelData.kind
                width: kindLabel.width + units.gu(3)
                height: units.gu(4)
                radius: height / 2
                color: chosen ? "#e62117" : theme.palette.normal.base

                Label {
                    id: kindLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: parent.chosen ? "white" : theme.palette.normal.baseText
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: page.setKind(modelData.kind)
                }
            }
        }
    }

    VideoListView {
        anchors {
            top: kinds.bottom
            topMargin: units.gu(1)
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: page.kind === "video"
        app: page.app
        model: videoResults
        loadingMore: page.loadingMore
        onEndReached: page.loadMore()
    }

    ChannelListView {
        anchors {
            top: kinds.bottom
            topMargin: units.gu(1)
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: page.kind === "channel"
        app: page.app
        model: channelResults
        loadingMore: page.loadingMore
        onEndReached: page.loadMore()
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: page.busy
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: page.errorText !== ""
        text: page.errorText
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
