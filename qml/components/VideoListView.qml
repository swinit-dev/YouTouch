import QtQuick 2.12
import Lomiri.Components 1.3

ListView {
    id: list
    property var app
    property bool loadingMore: false
    signal endReached()
    clip: true

    function checkEnd() {
        if (list.count > 0 && list.contentY + list.height >= list.contentHeight - units.gu(30)) {
            list.endReached();
        }
    }

    onContentYChanged: list.checkEnd()
    onCountChanged: list.checkEnd()

    footer: Item {
        width: list.width
        height: list.loadingMore ? units.gu(7) : 0

        ActivityIndicator {
            anchors.centerIn: parent
            running: list.loadingMore
            visible: list.loadingMore
        }
    }

    delegate: ListItem {
        height: layout.height + (divider.visible ? divider.height : 0)
        onClicked: list.app.openVideo({
            videoId: model.videoId,
            title: model.title,
            channel: model.channel,
            channelId: model.channelId,
            channelAvatar: model.channelAvatar,
            thumbnail: model.thumbnail,
            duration: model.duration
        })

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
