import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Content 1.3

Page {
    id: page
    property var app
    property string fileUrl
    property var activeTransfer: null

    header: PageHeader {
        id: header
        title: "Save exported data"
    }

    ContentItem {
        id: exportItem
        url: page.fileUrl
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
        contentType: ContentType.Documents
        handler: ContentHandler.Destination

        onPeerSelected: {
            page.activeTransfer = peer.request();
            page.activeTransfer.items = [exportItem];
            page.activeTransfer.state = ContentTransfer.Charged;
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
            var state = page.activeTransfer.state;
            if (state === ContentTransfer.Collected || state === ContentTransfer.Finalized || state === ContentTransfer.Aborted) {
                page.app.stack.pop();
            }
        }
    }
}
