import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Page {
    id: page
    property var app
    property bool refreshing: false
    property var video

    header: PageHeader {
        id: header
        title: "Add to playlist"
        trailingActionBar.actions: [
            Action {
                iconName: "add"
                text: "New playlist"
                onTriggered: page.promptCreate()
            }
        ]
    }

    ListModel {
        id: playlists
    }

    function reload() {
        page.app.py.call("backend.playlists_list", [page.video.videoId], function(reply) {
            page.refreshing = false;
            playlists.clear();
            for (var i = 0; i < reply.items.length; i++) {
                playlists.append(reply.items[i]);
            }
        });
    }

    function toggle(playlistId) {
        page.app.py.call("backend.playlist_toggle", [playlistId, page.video.videoId, page.video], function(reply) {
            page.reload();
        });
    }

    function promptCreate() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PlaylistNameDialog.qml"), page, {});
        dialog.named.connect(function(name) {
            page.app.py.call("backend.playlist_create", [name], function(created) {
                page.toggle(created.playlistId);
            });
        });
    }

    Component.onCompleted: page.reload()

    ListView {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: true
        model: playlists

        PullToRefresh {
            refreshing: page.refreshing
            onRefresh: {
                page.refreshing = true;
                page.reload();
            }
        }

        delegate: ListItem {
            height: layout.height + (divider.visible ? divider.height : 0)
            onClicked: page.toggle(model.playlistId)

            ListItemLayout {
                id: layout
                title.text: model.name
                subtitle.text: model.count === 1 ? "1 video" : model.count + " videos"

                Icon {
                    SlotsLayout.position: SlotsLayout.Trailing
                    width: units.gu(3)
                    height: width
                    name: "tick"
                    visible: model.contains
                    color: theme.palette.normal.positive
                }
            }
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: playlists.count === 0
        text: "Create a playlist to organize your videos."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
