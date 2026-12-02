import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Content 1.3

Page {
    id: page
    property var app
    property string title: "Choose a file"
    property string kind: "document"
    property var activeTransfer: null
    signal picked(string url)

    header: PageHeader {
        id: header
        title: page.title
    }

    ContentPeerPicker {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        visible: page.activeTransfer === null
        showTitle: false
        contentType: page.kind === "image" ? ContentType.Pictures : ContentType.Documents
        handler: ContentHandler.Source

        onPeerSelected: {
            peer.selectionType = ContentTransfer.Single;
            page.activeTransfer = peer.request();
        }
        onCancelPressed: page.app.stack.pop()
    }

    ContentTransferHint {
        anchors.fill: parent
        activeTransfer: page.activeTransfer
    }

    Connections {
        target: page.activeTransfer
        onStateChanged: {
            if (page.activeTransfer.state === ContentTransfer.Charged && page.activeTransfer.items.length > 0) {
                page.picked(page.activeTransfer.items[0].url);
                page.app.stack.pop();
            }
        }
    }
}
