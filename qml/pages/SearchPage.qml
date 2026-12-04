import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var app

    header: PageHeader {
        id: header
        title: "Search"
    }

    SearchView {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        app: page.app
        autoFocus: true
    }
}
