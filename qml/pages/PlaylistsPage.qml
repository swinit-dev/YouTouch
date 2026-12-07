import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import "../components"

Page {
    id: page
    property var app
    property bool refreshing: false
    property bool refreshOnShow: page.active

    header: PageHeader {
        id: header
        title: "Playlists"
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
        page.app.py.call("backend.playlists_list", [""], function(reply) {
            page.refreshing = false;
            playlists.clear();
            for (var i = 0; i < reply.items.length; i++) {
                playlists.append(reply.items[i]);
            }
        });
    }

    function promptCreate() {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PlaylistNameDialog.qml"), page, {});
        dialog.named.connect(function(name) {
            page.app.py.call("backend.playlist_create", [name], function(reply) {
                page.reload();
            });
        });
    }

    function promptRename(playlistId, name) {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/PlaylistNameDialog.qml"), page, {
            initial: name,
            confirmText: "Rename"
        });
        dialog.named.connect(function(value) {
            page.app.py.call("backend.playlist_rename", [playlistId, value], function(reply) {
                page.reload();
            });
        });
    }

    function confirmDelete(playlistId, name) {
        var dialog = PopupUtils.open(Qt.resolvedUrl("../components/ConfirmDialog.qml"), page, {
            title: "Delete playlist?",
            text: "The playlist \"" + name + "\" will be deleted. The videos themselves are not removed.",
            confirmText: "Delete"
        });
        dialog.confirmed.connect(function() {
            page.app.py.call("backend.playlist_delete", [playlistId], function(reply) {
                page.reload();
            });
        });
    }

    onRefreshOnShowChanged: {
        if (page.refreshOnShow) {
            page.reload();
        }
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
            onClicked: page.app.openPlaylist(model.playlistId, model.name)

            leadingActions: ListItemActions {
                actions: [
                    Action {
                        iconName: "delete"
                        text: "Delete"
                        onTriggered: page.confirmDelete(model.playlistId, model.name)
                    }
                ]
            }

            trailingActions: ListItemActions {
                actions: [
                    Action {
                        iconName: "edit"
                        text: "Rename"
                        onTriggered: page.promptRename(model.playlistId, model.name)
                    }
                ]
            }

            ListItemLayout {
                id: layout
                title.text: model.name
                subtitle.text: model.count === 1 ? "1 video" : model.count + " videos"

                Icon {
                    SlotsLayout.position: SlotsLayout.Leading
                    width: units.gu(3)
                    height: width
                    name: "media-playlist"
                    color: theme.palette.normal.baseText
                }

                ProgressionSlot {}
            }
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: playlists.count === 0
        text: "No playlists yet. Tap + to create one."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
