import QtQuick 2.12
import Lomiri.Components 1.3

ListView {
    id: list
    property var py
    property var stack
    clip: true

    delegate: ListItem {
        height: layout.height + (divider.visible ? divider.height : 0)
        onClicked: list.stack.push(Qt.resolvedUrl("../pages/PlayerPage.qml"), {
            py: list.py,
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
