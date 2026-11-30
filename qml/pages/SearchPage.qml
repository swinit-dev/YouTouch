import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var py
    property var stack
    property bool busy: false
    property string errorText: ""

    header: PageHeader {
        id: header
        title: "Search"
    }

    ListModel {
        id: results
    }

    function runSearch(query) {
        var trimmed = query.trim();
        if (trimmed === "") {
            return;
        }
        page.busy = true;
        page.errorText = "";
        results.clear();
        page.py.call("backend.search", [trimmed], function(reply) {
            page.busy = false;
            if (reply.error) {
                page.errorText = reply.error;
                return;
            }
            for (var i = 0; i < reply.items.length; i++) {
                results.append(reply.items[i]);
            }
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

    VideoListView {
        anchors {
            top: searchField.bottom
            topMargin: units.gu(1)
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        py: page.py
        stack: page.stack
        model: results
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
