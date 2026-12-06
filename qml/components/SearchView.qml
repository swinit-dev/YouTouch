import QtQuick 2.12
import Lomiri.Components 1.3

Item {
    id: view
    property var app
    property bool autoFocus: false
    property string kind: "video"
    property bool busy: false
    property bool refreshing: false
    property bool loadingMore: false
    property string errorText: ""
    property string nextToken: ""
    property string lastQuery: ""
    property int requestCounter: 0
    property var seen: ({})

    ListModel {
        id: videoResults
    }

    ListModel {
        id: channelResults
    }

    function focusField() {
        searchField.forceActiveFocus();
    }

    function append(items, kind) {
        var model = kind === "channel" ? channelResults : videoResults;
        var seen = view.seen;
        var added = 0;
        for (var i = 0; i < items.length; i++) {
            var key = kind === "channel" ? items[i].channelId : items[i].videoId;
            if (seen[key]) {
                continue;
            }
            seen[key] = true;
            model.append(items[i]);
            added = added + 1;
        }
        view.seen = seen;
        return added;
    }

    function refresh() {
        if (view.lastQuery === "" || view.busy) {
            view.refreshing = false;
            return;
        }
        view.refreshing = true;
        view.start();
    }

    function start() {
        if (view.lastQuery === "") {
            return;
        }
        view.busy = true;
        view.errorText = "";
        view.nextToken = "";
        view.seen = ({});
        view.requestCounter = view.requestCounter + 1;
        var current = view.requestCounter;
        var kind = view.kind;
        videoResults.clear();
        channelResults.clear();
        view.app.py.call("backend.search", [view.lastQuery, kind], function(reply) {
            if (current !== view.requestCounter) {
                return;
            }
            view.busy = false;
            view.refreshing = false;
            if (reply.error) {
                view.errorText = reply.error;
                return;
            }
            view.append(reply.items, kind);
            view.nextToken = reply.next;
        });
    }

    function runSearch(text) {
        var trimmed = text.trim();
        if (trimmed === "") {
            return;
        }
        view.lastQuery = trimmed;
        view.start();
    }

    function submit(text, searchIfPlain) {
        var trimmed = text.trim();
        if (trimmed === "") {
            return;
        }
        if (!view.app.searchUrls) {
            view.runSearch(trimmed);
            return;
        }
        view.errorText = "";
        view.app.py.call("backend.open_url", [trimmed], function(reply) {
            if (reply.error) {
                view.errorText = reply.error;
            } else if (reply.type === "video") {
                view.app.openVideoById(reply.videoId);
            } else if (reply.type === "channel") {
                view.app.openChannel(reply.channel);
            } else if (searchIfPlain) {
                view.runSearch(trimmed);
            }
        });
    }

    function pasteFromClipboard() {
        searchField.forceActiveFocus();
        searchField.selectAll();
        searchField.paste();
        view.submit(searchField.text, false);
    }

    function setKind(kind) {
        if (kind === view.kind) {
            return;
        }
        view.kind = kind;
        view.start();
    }

    function loadMore() {
        if (view.loadingMore || view.busy || view.nextToken === "") {
            return;
        }
        view.loadingMore = true;
        var current = view.requestCounter;
        var kind = view.kind;
        view.app.py.call("backend.search_more", [view.nextToken, kind], function(reply) {
            if (current !== view.requestCounter) {
                return;
            }
            view.loadingMore = false;
            if (reply.error) {
                view.nextToken = "";
                return;
            }
            var added = view.append(reply.items, kind);
            view.nextToken = reply.next;
            if (added === 0) {
                view.loadMore();
            }
        });
    }

    Component.onCompleted: {
        if (view.autoFocus) {
            searchField.forceActiveFocus();
        }
    }

    Item {
        id: searchRow
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            margins: units.gu(1)
        }
        height: searchField.height

        TextField {
            id: searchField
            anchors {
                left: parent.left
                right: pasteButton.visible ? pasteButton.left : parent.right
                rightMargin: pasteButton.visible ? units.gu(1) : 0
            }
            placeholderText: view.app.searchUrls ? "Search on YouTube or paste an URL" : "Search on YouTube"
            inputMethodHints: Qt.ImhNoPredictiveText
            onAccepted: view.submit(text, true)
        }

        AbstractButton {
            id: pasteButton
            visible: view.app.searchUrls
            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            width: units.gu(5)
            height: searchField.height
            onClicked: view.pasteFromClipboard()

            Icon {
                anchors.centerIn: parent
                width: units.gu(3)
                height: width
                name: "edit-paste"
                color: theme.palette.normal.baseText
            }
        }
    }

    Row {
        id: kinds
        anchors {
            top: searchRow.bottom
            topMargin: units.gu(1)
            left: parent.left
            leftMargin: units.gu(1)
        }
        height: units.gu(4)
        spacing: units.gu(1)

        Repeater {
            model: [{label: "Videos", kind: "video"}, {label: "Channels", kind: "channel"}]

            delegate: Rectangle {
                property bool chosen: view.kind === modelData.kind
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
                    onClicked: view.setKind(modelData.kind)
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
        visible: view.kind === "video"
        app: view.app
        model: videoResults
        loadingMore: view.loadingMore
        refreshing: view.refreshing
        onEndReached: view.loadMore()
        onRefreshRequested: view.refresh()
    }

    ChannelListView {
        anchors {
            top: kinds.bottom
            topMargin: units.gu(1)
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: view.kind === "channel"
        app: view.app
        model: channelResults
        loadingMore: view.loadingMore
        refreshing: view.refreshing
        onEndReached: view.loadMore()
        onRefreshRequested: view.refresh()
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: view.busy && !view.refreshing
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: view.errorText !== ""
        text: view.errorText
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
