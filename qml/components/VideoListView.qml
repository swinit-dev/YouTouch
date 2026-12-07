import QtQuick 2.12
import Lomiri.Components 1.3

Item {
    id: root
    property var app
    property var model
    property bool loadingMore: false
    property bool removable: false
    property bool refreshing: false
    readonly property int columns: root.width >= units.gu(80) ? Math.max(2, Math.floor(root.width / units.gu(38))) : 1
    signal endReached()
    signal refreshRequested()
    signal removeRequested(string videoId, int index)

    function openItem(video) {
        root.app.openVideo(video);
    }

    Loader {
        anchors.fill: parent
        sourceComponent: root.columns > 1 ? gridComponent : listComponent
    }

    Component {
        id: listComponent

        ListView {
            id: list
            clip: true
            model: root.model

            function checkEnd() {
                if (list.count > 0 && list.contentY + list.height >= list.contentHeight - units.gu(30)) {
                    root.endReached();
                }
            }

            onContentYChanged: list.checkEnd()
            onCountChanged: list.checkEnd()

            Connections {
                target: root
                onLoadingMoreChanged: {
                    if (!root.loadingMore) {
                        list.checkEnd();
                    }
                }
            }

            PullToRefresh {
                refreshing: root.refreshing
                onRefresh: root.refreshRequested()
            }

            footer: Item {
                width: list.width
                height: root.loadingMore ? units.gu(7) : 0

                ActivityIndicator {
                    anchors.centerIn: parent
                    running: root.loadingMore
                    visible: root.loadingMore
                }
            }

            delegate: ListItem {
                height: layout.height + (divider.visible ? divider.height : 0)
                leadingActions: root.removable ? removeActions : null
                onPressedChanged: {
                    if (pressed && !model.file) {
                        root.app.prefetch(model.videoId);
                    }
                }
                onClicked: root.openItem({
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

                ListItemActions {
                    id: removeActions
                    actions: [
                        Action {
                            iconName: "delete"
                            text: "Remove"
                            onTriggered: root.removeRequested(model.videoId, index)
                        }
                    ]
                }

                ListItemLayout {
                    id: layout
                    title.text: model.title
                    title.maximumLineCount: 2
                    subtitle.text: model.channel + (model.meta !== "" ? " • " + model.meta : "")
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
    }

    Component {
        id: gridComponent

        GridView {
            id: grid
            clip: true
            model: root.model
            cellWidth: Math.floor(grid.width / root.columns)
            cellHeight: Math.floor((cellWidth - units.gu(2)) * 9 / 16) + units.gu(10)

            function checkEnd() {
                if (grid.count > 0 && grid.contentY + grid.height >= grid.contentHeight - units.gu(30)) {
                    root.endReached();
                }
            }

            onContentYChanged: grid.checkEnd()
            onCountChanged: grid.checkEnd()

            Connections {
                target: root
                onLoadingMoreChanged: {
                    if (!root.loadingMore) {
                        grid.checkEnd();
                    }
                }
            }

            PullToRefresh {
                refreshing: root.refreshing
                onRefresh: root.refreshRequested()
            }

            footer: Item {
                width: grid.width
                height: root.loadingMore ? units.gu(7) : 0

                ActivityIndicator {
                    anchors.centerIn: parent
                    running: root.loadingMore
                    visible: root.loadingMore
                }
            }

            delegate: Item {
                width: grid.cellWidth
                height: grid.cellHeight

                Column {
                    anchors {
                        fill: parent
                        margins: units.gu(1)
                    }
                    spacing: units.gu(0.5)

                    Image {
                        width: parent.width
                        height: Math.floor(width * 9 / 16)
                        source: model.thumbnail
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true

                        Rectangle {
                            anchors {
                                right: parent.right
                                bottom: parent.bottom
                                margins: units.gu(0.5)
                            }
                            visible: model.duration !== ""
                            width: durationLabel.width + units.gu(1)
                            height: durationLabel.height + units.gu(0.4)
                            radius: units.dp(3)
                            color: "#cc000000"

                            Label {
                                id: durationLabel
                                anchors.centerIn: parent
                                text: model.duration
                                textSize: Label.XSmall
                                color: "white"
                            }
                        }
                    }

                    Label {
                        width: parent.width
                        text: model.title
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Label {
                        width: parent.width
                        text: model.channel + (model.meta !== "" ? " • " + model.meta : "")
                        elide: Text.ElideRight
                        textSize: Label.Small
                        color: theme.palette.normal.backgroundSecondaryText
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    onPressed: {
                        if (!model.file) {
                            root.app.prefetch(model.videoId);
                        }
                        mouse.accepted = true;
                    }
                    onClicked: root.openItem({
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
                }

                AbstractButton {
                    visible: root.removable
                    anchors {
                        top: parent.top
                        right: parent.right
                        margins: units.gu(1.5)
                    }
                    width: units.gu(4)
                    height: units.gu(4)
                    onClicked: root.removeRequested(model.videoId, index)

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        color: "#cc000000"
                    }

                    Icon {
                        anchors.centerIn: parent
                        width: units.gu(2.2)
                        height: width
                        name: "delete"
                        color: "white"
                    }
                }
            }
        }
    }
}
