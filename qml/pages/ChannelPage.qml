import QtQuick 2.12
import QtQuick.Layouts 1.3
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var app
    property var channel
    property string name: channel.name || ""
    property string avatar: channel.avatar || ""
    property string subscribers: ""
    property bool subscribed: false
    property bool busy: true
    property bool loadingMore: false
    property string errorText: ""
    property string nextToken: ""
    property var seen: ({})

    header: PageHeader {
        id: header
        title: page.name
    }

    ListModel {
        id: results
    }

    function append(items) {
        var seen = page.seen;
        for (var i = 0; i < items.length; i++) {
            if (seen[items[i].videoId]) {
                continue;
            }
            seen[items[i].videoId] = true;
            results.append(items[i]);
        }
        page.seen = seen;
    }

    function toggleSubscription() {
        page.app.py.call("backend.toggle_subscription", [page.channel.channelId, page.name, page.avatar], function(reply) {
            page.subscribed = reply.subscribed;
            page.app.libraryChanged();
        });
    }

    function loadMore() {
        if (page.loadingMore || page.busy || page.nextToken === "") {
            return;
        }
        page.loadingMore = true;
        page.app.py.call("backend.channel_more", [page.channel.channelId, page.nextToken, page.name, page.avatar], function(reply) {
            page.loadingMore = false;
            if (reply.error) {
                page.nextToken = "";
                return;
            }
            page.append(reply.items);
            page.nextToken = reply.next;
        });
    }

    Component.onCompleted: {
        page.app.py.call("backend.library_state", ["", page.channel.channelId], function(state) {
            page.subscribed = state.subscribed;
        });
        page.app.py.call("backend.channel", [page.channel.channelId], function(reply) {
            page.busy = false;
            if (reply.error) {
                page.errorText = reply.error;
                return;
            }
            if (reply.info.name !== "") {
                page.name = reply.info.name;
            }
            if (reply.info.avatar !== "") {
                page.avatar = reply.info.avatar;
            }
            page.subscribers = reply.info.subscribers;
            page.append(reply.items);
            page.nextToken = reply.next;
        });
    }

    Item {
        id: info
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
        }
        height: units.gu(14)

        RowLayout {
            anchors {
                fill: parent
                margins: units.gu(2)
            }
            spacing: units.gu(2)

            AvatarShape {
                Layout.preferredWidth: units.gu(10)
                Layout.preferredHeight: units.gu(10)
                imageSource: page.avatar
            }

            Column {
                Layout.fillWidth: true
                spacing: units.gu(1)

                Label {
                    width: parent.width
                    text: page.name
                    textSize: Label.Large
                    elide: Text.ElideRight
                }

                Label {
                    width: parent.width
                    visible: page.subscribers !== ""
                    text: page.subscribers
                    textSize: Label.Small
                    color: theme.palette.normal.backgroundSecondaryText
                }

                Button {
                    text: page.subscribed ? "Subscribed" : "Subscribe"
                    iconName: "notification"
                    color: page.subscribed ? theme.palette.normal.base : "#e62117"
                    width: page.subscribed ? units.gu(15) : units.gu(14)
                    onClicked: page.toggleSubscription()
                }
            }
        }
    }

    VideoListView {
        anchors {
            top: info.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        app: page.app
        model: results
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
