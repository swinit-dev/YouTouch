import QtQuick 2.12
import QtQuick.Layouts 1.3
import Lomiri.Components 1.3
import "../components"

Page {
    id: shell
    objectName: "mainShell"
    property var app
    property int current: 0
    property var titles: ["YouTouch", "Subscriptions", "Shorts", "Me"]
    readonly property int tabCount: shell.app.shortsDisabled ? 3 : 4

    header: PageHeader {
        id: header
        title: shell.titles[shell.current]
        trailingActionBar.actions: [
            Action {
                iconName: "search"
                text: "Search"
                visible: !(shell.current === 0 && shell.app.feedDisabled)
                onTriggered: shell.app.openSearch()
            }
        ]
    }

    Shortcut {
        sequence: "Ctrl+F"
        enabled: shell.active
        onActivated: {
            if (shell.current === 0 && shell.app.feedDisabled) {
                homeTab.focusSearch();
            } else {
                shell.app.openSearch();
            }
        }
    }

    Shortcut {
        sequence: "Ctrl+1"
        enabled: shell.active
        onActivated: shell.current = 0
    }

    Shortcut {
        sequence: "Ctrl+2"
        enabled: shell.active
        onActivated: shell.current = 1
    }

    Shortcut {
        sequence: "Ctrl+3"
        enabled: shell.active && !shell.app.shortsDisabled
        onActivated: shell.current = 2
    }

    Shortcut {
        sequence: "Ctrl+4"
        enabled: shell.active
        onActivated: shell.current = 3
    }

    Connections {
        target: shell.app
        onShortRequested: {
            shortsTab.startWith(videoId);
            shell.current = 2;
        }
        onShortsDisabledChanged: {
            if (shell.app.shortsDisabled && shell.current === 2) {
                shell.current = 0;
            }
        }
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
            id: homeTab
            app: shell.app
            active: shell.current === 0 && shell.active
        }

        SubscriptionsTab {
            app: shell.app
            active: shell.current === 1 && shell.active
        }

        ShortsTab {
            id: shortsTab
            app: shell.app
            active: shell.current === 2 && shell.active && !shell.app.shortsDisabled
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
                width: parent.width / shell.tabCount
                height: parent.height
                label: "Home"
                iconName: "home"
                active: shell.current === 0
                onClicked: shell.current = 0
            }

            TabButton {
                width: parent.width / shell.tabCount
                height: parent.height
                label: "Subscriptions"
                iconName: "contact-group"
                active: shell.current === 1
                onClicked: shell.current = 1
            }

            TabButton {
                visible: !shell.app.shortsDisabled
                width: parent.width / shell.tabCount
                height: parent.height
                label: "Shorts"
                iconName: "livetv"
                active: shell.current === 2
                onClicked: shell.current = 2
            }

            TabButton {
                width: parent.width / shell.tabCount
                height: parent.height
                label: "Me"
                iconName: "contact"
                active: shell.current === 3
                onClicked: shell.current = 3
            }
        }
    }
}
