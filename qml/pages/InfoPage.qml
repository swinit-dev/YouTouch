import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var app
    property string appName: "YouTouch"
    property string version: ""
    property string description: ""

    header: PageHeader {
        id: header
        title: "Info"
    }

    Component.onCompleted: page.app.py.call("backend.app_info", [], function(info) {
        page.appName = info.name;
        page.version = info.version;
        page.description = info.description;
    })

    Flickable {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        contentHeight: column.height + units.gu(4)
        clip: true

        Column {
            id: column
            width: parent.width - units.gu(4)
            x: units.gu(2)
            spacing: units.gu(2)
            topPadding: units.gu(4)

            AvatarShape {
                anchors.horizontalCenter: parent.horizontalCenter
                width: units.gu(16)
                height: units.gu(16)
                imageSource: Qt.resolvedUrl("../../assets/logo.svg")
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.appName
                textSize: Label.XLarge
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: page.version !== ""
                text: "Version " + page.version
                color: theme.palette.normal.backgroundSecondaryText
            }

            Label {
                width: parent.width
                text: page.description
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }

            Label {
                width: parent.width
                text: "Your account, likes, dislikes, subscriptions and downloads are stored only on this device.\n\nBuilt with QML, Python, yt-dlp and QuickJS-NG. Free software under the GNU GPL v3.\n\nYouTouch is an independent project and is not affiliated with YouTube or Google."
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                textSize: Label.Small
                color: theme.palette.normal.backgroundSecondaryText
            }
        }
    }
}
