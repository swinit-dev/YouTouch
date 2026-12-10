import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Item {
    id: tab
    property var app

    Flickable {
        anchors.fill: parent
        contentHeight: column.height + units.gu(4)
        clip: true

        Column {
            id: column
            width: Math.min(parent.width, units.gu(80))
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: units.gu(2)
            topPadding: units.gu(3)

            AvatarShape {
                anchors.horizontalCenter: parent.horizontalCenter
                width: units.gu(14)
                height: units.gu(14)
                imageSource: tab.app.avatar
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tab.app.hasProfile ? tab.app.username : "No local account yet"
                textSize: Label.Large
            }

            Label {
                width: parent.width - units.gu(4)
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Local account. Your likes, dislikes, subscriptions, history, playlists and downloads stay on this device and are not sent to YouTube."
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                textSize: Label.Small
                color: theme.palette.normal.backgroundSecondaryText
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: tab.app.hasProfile ? "Edit profile" : "Create local account"
                color: theme.palette.normal.positive
                onClicked: tab.app.openProfile(!tab.app.hasProfile)
            }

            Column {
                width: parent.width

                ListItem {
                    height: units.gu(7)
                    onClicked: tab.app.openContinue()

                    ListItemLayout {
                        title.text: "Continue watching"

                        Icon {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(3)
                            height: width
                            name: "media-playback-start"
                            color: theme.palette.normal.baseText
                        }

                        ProgressionSlot {}
                    }
                }

                ListItem {
                    height: units.gu(7)
                    onClicked: tab.app.openDownloads()

                    ListItemLayout {
                        title.text: "Downloads"

                        Icon {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(3)
                            height: width
                            name: "document-save"
                            color: theme.palette.normal.baseText
                        }

                        ProgressionSlot {}
                    }
                }

                ListItem {
                    height: units.gu(7)
                    onClicked: tab.app.openHistory()

                    ListItemLayout {
                        title.text: "History"

                        Icon {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(3)
                            height: width
                            name: "history"
                            color: theme.palette.normal.baseText
                        }

                        ProgressionSlot {}
                    }
                }

                ListItem {
                    height: units.gu(7)
                    onClicked: tab.app.openPlaylists()

                    ListItemLayout {
                        title.text: "Playlists"

                        Icon {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(3)
                            height: width
                            name: "media-playlist"
                            color: theme.palette.normal.baseText
                        }

                        ProgressionSlot {}
                    }
                }

                ListItem {
                    height: units.gu(7)
                    onClicked: tab.app.openLiked()

                    ListItemLayout {
                        title.text: "Liked videos"

                        Icon {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(3)
                            height: width
                            name: "thumb-up"
                            color: theme.palette.normal.baseText
                        }

                        ProgressionSlot {}
                    }
                }

                ListItem {
                    height: units.gu(7)
                    onClicked: tab.app.openSettings()

                    ListItemLayout {
                        title.text: "Settings"

                        Icon {
                            SlotsLayout.position: SlotsLayout.Leading
                            width: units.gu(3)
                            height: width
                            name: "settings"
                            color: theme.palette.normal.baseText
                        }

                        ProgressionSlot {}
                    }
                }
            }
        }
    }
}
