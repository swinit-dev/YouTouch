import QtQuick 2.12
import Lomiri.Components 1.3

Page {
    id: page
    property var py
    property var stack
    property bool busy: false
    property string errorText: ""

    header: PageHeader {
        id: header
        title: "YouTouch"
        trailingActionBar.actions: [
            Action {
                iconName: "settings"
                text: "Settings"
                onTriggered: page.stack.push(Qt.resolvedUrl("SettingsPage.qml"), {py: page.py})
            }
        ]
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
        py.call("backend.search", [trimmed], function(reply) {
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

    ListView {
        anchors {
            top: searchField.bottom
            topMargin: units.gu(1)
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: true
        model: results
        delegate: ListItem {
            height: layout.height + (divider.visible ? divider.height : 0)
            onClicked: page.stack.push(Qt.resolvedUrl("PlayerPage.qml"), {
                py: page.py,
                videoId: model.videoId,
                videoTitle: model.title
            })

            ListItemLayout {
                id: layout
                title.text: model.title
                title.maximumLineCount: 2
                subtitle.text: model.channel
                summary.text: model.duration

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
