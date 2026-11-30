import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var py
    property var stack
    property bool busy: false
    property string errorText: ""
    property int selected: -1
    property int requestCounter: 0
    property var categories: [
        {label: "Music", query: "trending music"},
        {label: "Gaming", query: "gaming highlights"},
        {label: "News", query: "news today"},
        {label: "Technology", query: "tech news"},
        {label: "Sports", query: "sports highlights"},
        {label: "Science", query: "science explained"},
        {label: "Cooking", query: "cooking recipes"},
        {label: "Podcasts", query: "podcast full episode"}
    ]

    header: PageHeader {
        id: header
        title: "YouTouch"
        trailingActionBar.actions: [
            Action {
                iconName: "search"
                text: "Search"
                onTriggered: page.stack.push(Qt.resolvedUrl("SearchPage.qml"), {py: page.py, stack: page.stack})
            },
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

    function loadCategory(index) {
        page.selected = index;
        page.busy = true;
        page.errorText = "";
        page.requestCounter = page.requestCounter + 1;
        var current = page.requestCounter;
        results.clear();
        page.py.call("backend.search", [page.categories[index].query], function(reply) {
            if (current !== page.requestCounter) {
                return;
            }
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

    Component.onCompleted: page.loadCategory(0)

    ListView {
        id: chips
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
        }
        height: units.gu(6)
        orientation: ListView.Horizontal
        spacing: units.gu(1)
        leftMargin: units.gu(1)
        rightMargin: units.gu(1)
        clip: true
        model: page.categories

        delegate: Item {
            width: chipLabel.width + units.gu(3)
            height: chips.height

            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: units.gu(4)
                radius: height / 2
                color: index === page.selected ? "#e62117" : theme.palette.normal.base

                Label {
                    id: chipLabel
                    anchors.centerIn: parent
                    text: modelData.label
                    color: index === page.selected ? "white" : theme.palette.normal.baseText
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: page.loadCategory(index)
            }
        }
    }

    VideoListView {
        anchors {
            top: chips.bottom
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
