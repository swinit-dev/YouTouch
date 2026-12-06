import QtQuick 2.12
import Lomiri.Components 1.3

ListView {
    id: list
    property var app
    property bool loadingMore: false
    property bool refreshing: false
    signal endReached()
    signal refreshRequested()
    clip: true

    function checkEnd() {
        if (list.count > 0 && list.contentY + list.height >= list.contentHeight - units.gu(30)) {
            list.endReached();
        }
    }

    onContentYChanged: list.checkEnd()
    onCountChanged: list.checkEnd()
    onLoadingMoreChanged: {
        if (!list.loadingMore) {
            list.checkEnd();
        }
    }

    PullToRefresh {
        refreshing: list.refreshing
        onRefresh: list.refreshRequested()
    }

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
        onClicked: list.app.openChannel({
            channelId: model.channelId,
            name: model.name,
            avatar: model.avatar
        })

        ListItemLayout {
            id: layout
            title.text: model.name
            subtitle.text: model.meta

            AvatarShape {
                SlotsLayout.position: SlotsLayout.Leading
                width: units.gu(7)
                height: units.gu(7)
                imageSource: model.avatar
            }
        }
    }
}
