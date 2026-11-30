import QtQuick 2.12
import Lomiri.Components 1.3

Item {
    id: button
    property alias iconName: icon.name
    signal clicked()
    width: units.gu(5)
    height: units.gu(5)

    Icon {
        id: icon
        anchors.centerIn: parent
        width: units.gu(2.6)
        height: width
        color: "white"
    }

    MouseArea {
        anchors.fill: parent
        onClicked: button.clicked()
    }
}
