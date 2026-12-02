import QtQuick 2.12
import Lomiri.Components 1.3

Item {
    id: tab
    property string label
    property string iconName: ""
    property string iconSource: ""
    property bool active: false
    signal clicked()

    Column {
        anchors.centerIn: parent
        spacing: units.gu(0.4)

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: units.gu(2.8)
            height: width
            name: tab.iconSource === "" ? tab.iconName : ""
            source: tab.iconSource
            color: tab.active ? "#e62117" : theme.palette.normal.backgroundSecondaryText
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: tab.label
            textSize: Label.XSmall
            color: tab.active ? "#e62117" : theme.palette.normal.backgroundSecondaryText
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: tab.clicked()
    }
}
