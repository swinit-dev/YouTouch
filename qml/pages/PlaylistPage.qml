import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import "../components"

Page {
    id: page
    property var app
    property string playlistId
    property string name: ""
    property bool refreshing: false
    property bool visibleNow: page.active

    header: PageHeader {
        id: header
        title: page.name
        trailingActionBar.actions: [
            Action {
                iconName: "edit"
                text: "Rename"
                onTriggered: page.promptRename()
            }
        ]
    }

    ListModel {
        id: results
    }

    function reload() {
        page.app.py.call("backend.playlist_items", [page.playlistId], function(reply) {
            page.refreshing = false;
            results.clear();
            page.name = reply.name;
            for (var i = 0; i < reply.items.length; i++) {
                results.append(reply.items[i]);
            }
        });
    }

    function promptRename() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PlaylistNameDialog.qml"), page, {
            initial: page.name,
            confirmText: "Rename"
        });
        dialog.named.connect(function(name) {
            page.app.py.call("backend.playlist_rename", [page.playlistId, name], function(reply) {
                page.name = reply.name;
            });
        });
    }

    onVisibleNowChanged: {
        if (page.visibleNow) {
            page.reload();
        }
    }

    Component.onCompleted: page.reload()

    VideoListView {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        app: page.app
        model: results
        removable: true
        refreshing: page.refreshing
        onRefreshRequested: {
            page.refreshing = true;
            page.reload();
        }
        onRemoveRequested: {
            page.app.py.call("backend.playlist_remove", [page.playlistId, videoId], function(reply) {
                results.remove(index);
            });
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: results.count === 0
        text: "This playlist is empty. Open a video and tap Playlist to add it."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
