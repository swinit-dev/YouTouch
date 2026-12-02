import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var app

    header: PageHeader {
        id: header
        title: "Liked videos"
    }

    ListModel {
        id: results
    }

    Component.onCompleted: page.app.py.call("backend.likes_list", [], function(reply) {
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
    }

    Label {
        anchors.centerIn: parent
        width: parent.width - units.gu(4)
        visible: results.count === 0
        text: "Videos you like will appear here."
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
    }
}
