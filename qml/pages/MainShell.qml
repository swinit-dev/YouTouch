import QtQuick 2.12
import QtQuick.Layouts 1.3
import Lomiri.Components 1.3
import "../components"

Page {
    id: shell
    property var app
    property int current: 0
    property var titles: ["YouTouch", "Subscriptions", "Downloads", "Me"]

    header: PageHeader {
        id: header
        title: shell.titles[shell.current]
        trailingActionBar.actions: [
            Action {
                iconName: "search"
                text: "Search"
                onTriggered: shell.app.openSearch()
            }
        ]
    }

    StackLayout {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: bottomBar.top
        }
        currentIndex: shell.current

        HomeTab {
            app: shell.app
        }

        SubscriptionsTab {
            app: shell.app
            active: shell.current === 1
        }

        DownloadsTab {
            app: shell.app
            active: shell.current === 2
        }

        MeTab {
            app: shell.app
        }
    }

    Rectangle {
        id: bottomBar
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: units.gu(7)
        color: theme.palette.normal.background

        Rectangle {
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            height: units.dp(1)
            color: theme.palette.normal.base
        }

        Row {
            anchors.fill: parent

            TabButton {
                width: parent.width / 4
                height: parent.height
                label: "Home"
                iconName: "home"
                active: shell.current === 0
                onClicked: shell.current = 0
            }

            TabButton {
                width: parent.width / 4
                height: parent.height
                label: "Subscriptions"
                iconSource: Qt.resolvedUrl("../../assets/icons/subscriptions.svg")
                active: shell.current === 1
                onClicked: shell.current = 1
            }

            TabButton {
                width: parent.width / 4
                height: parent.height
                label: "Downloads"
                iconSource: Qt.resolvedUrl("../../assets/icons/download.svg")
                active: shell.current === 2
                onClicked: shell.current = 2
            }

            TabButton {
                width: parent.width / 4
                height: parent.height
                label: "Me"
                iconName: "contact"
                active: shell.current === 3
                onClicked: shell.current = 3
            }
        }
    }
}
