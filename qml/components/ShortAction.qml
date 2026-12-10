import QtQuick 2.12
import Lomiri.Components 1.3

Item {
    id: action
    property string label
    property string iconName
    property bool active: false
    signal clicked()

    width: units.gu(7)
    height: units.gu(8)

    Column {
        anchors.centerIn: parent
        spacing: units.gu(0.5)

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: units.gu(3.5)
            height: width
            name: action.iconName
            color: action.active ? "#e62117" : "white"
        }

        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: action.label
            textSize: Label.Small
            color: action.active ? "#e62117" : "white"
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: action.clicked()
    }
}
