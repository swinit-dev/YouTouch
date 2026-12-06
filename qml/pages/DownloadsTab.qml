import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Item {
    id: tab
    property var app
    property bool active: false
    property bool dirty: true
    property bool refreshing: false

    ListModel {
        id: downloads
    }

    function reload() {
        tab.dirty = false;
        tab.app.py.call("backend.downloads_list", [], function(reply) {
            tab.refreshing = false;
            downloads.clear();
            for (var i = 0; i < reply.items.length; i++) {
                downloads.append(reply.items[i]);
            }
        });
    }

    function remove(videoId, index) {
        tab.app.py.call("backend.download_delete", [videoId], function(reply) {
            downloads.remove(index);
            tab.app.libraryChanged();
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
        anchors.fill: parent
        clip: true
        model: downloads

        PullToRefresh {
            refreshing: tab.refreshing
            onRefresh: {
                tab.refreshing = true;
                tab.reload();
            }
        }

        delegate: ListItem {
            height: layout.height + (divider.visible ? divider.height : 0)

            leadingActions: ListItemActions {
                actions: [
                    Action {
                        iconName: "delete"
                        text: "Delete"
                        onTriggered: tab.remove(model.videoId, index)
                    }
                ]
            }

            onClicked: tab.app.openVideo({
                videoId: model.videoId,
                title: model.title,
                channel: model.channel,
                channelId: model.channelId,
                channelAvatar: model.channelAvatar,
                thumbnail: model.thumbnail,
                duration: model.duration,
                localFile: model.file,
                localKind: model.kind
            })

            ListItemLayout {
                id: layout
                title.text: model.title
                title.maximumLineCount: 2
                subtitle.text: model.channel + (model.meta !== "" ? " • " + model.meta : "")

                Image {
                    SlotsLayout.position: SlotsLayout.Leading
                    width: units.gu(14)
                    height: units.gu(8)
                    source: model.thumbnail
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
            }
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: downloads.count === 0
        text: "No downloads yet. Open a video and tap Download to save it as video or audio."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
