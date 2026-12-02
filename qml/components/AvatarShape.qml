import QtQuick 2.12
import Lomiri.Components 1.3

LomiriShape {
    id: shape
    property alias imageSource: image.source
    property string fallbackIcon: "contact"

    aspect: LomiriShape.Flat
    radius: "medium"
    backgroundColor: theme.palette.normal.base
    sourceFillMode: LomiriShape.PreserveAspectCrop
    source: Image {
        id: image
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 256
        sourceSize.height: 256
    }

    Icon {
        anchors.centerIn: parent
        width: parent.width * 0.5
        height: width
        name: shape.fallbackIcon
        color: theme.palette.normal.baseText
        visible: image.status !== Image.Ready
    }
}
