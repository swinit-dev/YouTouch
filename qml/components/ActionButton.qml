import QtQuick 2.12
import Lomiri.Components 1.3

Item {
    id: button
    property string label
    property string iconName: ""
    property string iconSource: ""
    property bool active: false
    signal clicked()
    height: units.gu(8)

    Column {
        anchors.centerIn: parent
        spacing: units.gu(0.6)

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: units.gu(3)
            height: width
            name: button.iconSource === "" ? button.iconName : ""
            source: button.iconSource
            color: button.active ? "#e62117" : theme.palette.normal.baseText
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: button.label
            textSize: Label.Small
            color: button.active ? "#e62117" : theme.palette.normal.baseText
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: button.clicked()
    }
}
