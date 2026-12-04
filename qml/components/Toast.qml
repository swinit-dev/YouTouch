import QtQuick 2.12
import Lomiri.Components 1.3

Rectangle {
    id: toast
    property string message: ""

    function show(text) {
        toast.message = text;
        hideTimer.restart();
    }

    anchors {
        horizontalCenter: parent.horizontalCenter
        bottom: parent.bottom
        bottomMargin: units.gu(4)
    }
    width: label.width + units.gu(4)
    height: units.gu(4.5)
    radius: height / 2
    color: "#cc000000"
    visible: hideTimer.running
    z: 10

    Label {
        id: label
        anchors.centerIn: parent
        text: toast.message
        color: "white"
    }

    Timer {
        id: hideTimer
        interval: 2000
    }
}
