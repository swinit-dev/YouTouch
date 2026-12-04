import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var app

    header: PageHeader {
        id: header
        title: "Continue watching"
    }

    ListModel {
        id: results
    }

    Component.onCompleted: page.app.py.call("backend.continue_list", [], function(reply) {
        for (var i = 0; i < reply.items.length; i++) {
            results.append(reply.items[i]);
        }
    })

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
        onRemoveRequested: {
            page.app.py.call("backend.progress_clear", [videoId], function(reply) {
                results.remove(index);
            });
        }
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: results.count === 0
        text: "Videos you have not finished will appear here."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
