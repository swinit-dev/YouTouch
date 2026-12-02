import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Item {
    id: tab
    property var app
    property bool active: false
    property bool dirty: true
    property bool busy: false
    property string errorText: ""

    ListModel {
        id: results
    }

    ListModel {
        id: channels
    }

    function reload() {
        tab.dirty = false;
        tab.busy = true;
        tab.errorText = "";
        tab.app.py.call("backend.subscriptions_feed", [], function(reply) {
            tab.busy = false;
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
        });
    }

    onActiveChanged: {
        if (tab.active && tab.dirty) {
            tab.reload();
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
    }

    ActivityIndicator {
        anchors.centerIn: parent
        running: tab.busy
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
