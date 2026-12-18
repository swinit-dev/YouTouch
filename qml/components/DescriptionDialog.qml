import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3

Dialog {
    id: dialog
    property string heading: ""
    property string stats: ""
    property string body: ""

    title: dialog.heading
    text: dialog.stats

    Flickable {
        width: parent ? parent.width : units.gu(30)
        height: Math.min(bodyLabel.height, units.gu(32))
        contentHeight: bodyLabel.height
        clip: true
        flickableDirection: Flickable.VerticalFlick

        Label {
            id: bodyLabel
            width: parent.width
            text: dialog.body
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
        }
    }

    Button {
        text: "Close"
        onClicked: PopupUtils.close(dialog)
    }
}
