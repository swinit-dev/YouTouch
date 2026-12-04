import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Content 1.3

Page {
    id: page
    property var app
    property string link
    property var activeTransfer: null

    header: PageHeader {
        id: header
        title: "Share"
    }

    ContentItem {
        id: linkItem
        url: page.link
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
        contentType: ContentType.Links
        handler: ContentHandler.Share

        onPeerSelected: {
            page.activeTransfer = peer.request();
            page.activeTransfer.items = [linkItem];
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
