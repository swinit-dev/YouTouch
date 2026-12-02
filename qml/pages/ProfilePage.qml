import QtQuick 2.12
import Lomiri.Components 1.3
import "../components"

Page {
    id: page
    property var app
    property bool firstRun: false
    property string pendingAvatar: ""
    property var selectedInterests: []
    property string errorText: ""
    property bool saving: false

    header: PageHeader {
        id: header
        title: page.firstRun ? "Create local account" : "Edit profile"
    }

    function toggleInterest(label) {
        var list = page.selectedInterests.slice();
        var position = list.indexOf(label);
        if (position >= 0) {
            list.splice(position, 1);
        } else {
            list.push(label);
        }
        page.selectedInterests = list;
    }

    function chooseImage() {
        var picker = page.app.stack.push(Qt.resolvedUrl("FilePickerPage.qml"), {app: page.app, title: "Choose image", kind: "image"});
        picker.picked.connect(function(url) {
            page.pendingAvatar = url;
        });
    }

    function save() {
        var name = usernameField.text.trim();
        if (name === "") {
            page.errorText = "Choose a username.";
            return;
        }
        page.errorText = "";
        page.saving = true;
        page.app.py.call("backend.profile_save", [name, page.pendingAvatar, page.selectedInterests], function(profile) {
            page.saving = false;
            page.app.applyProfile(profile);
            page.app.stack.pop();
        });
    }

    Component.onCompleted: {
        usernameField.text = page.app.username;
        page.selectedInterests = page.app.interests.slice();
    }

    Flickable {
        anchors {
            top: header.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        contentHeight: column.height + units.gu(4)
        clip: true

        Column {
            id: column
            width: parent.width - units.gu(4)
            x: units.gu(2)
            spacing: units.gu(2)
            topPadding: units.gu(2)

            Rectangle {
                width: parent.width
                height: notice.height + units.gu(3)
                radius: units.gu(1)
                color: theme.palette.normal.base

                Label {
                    id: notice
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                        margins: units.gu(1.5)
                    }
                    text: "This account is LOCAL. Your likes, dislikes, subscriptions and downloads are stored only on this device. They are not sent to YouTube and do not change your YouTube account."
                    wrapMode: Text.WordWrap
                }
            }

            AvatarShape {
                anchors.horizontalCenter: parent.horizontalCenter
                width: units.gu(14)
                height: units.gu(14)
                imageSource: page.pendingAvatar !== "" ? page.pendingAvatar : page.app.avatar
            }

            Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Choose image"
                onClicked: page.chooseImage()
            }

            TextField {
                id: usernameField
                width: parent.width
                placeholderText: "Username"
                maximumLength: 32
            }

            Label {
                text: "Interests (used to order and recommend videos)"
            }

            Flow {
                width: parent.width
                spacing: units.gu(1)

                Repeater {
                    model: page.app.categories

                    delegate: Rectangle {
                        property bool chosen: page.selectedInterests.indexOf(modelData.label) >= 0
                        width: interestLabel.width + units.gu(3)
                        height: units.gu(4)
                        radius: height / 2
                        color: chosen ? "#e62117" : theme.palette.normal.base

                        Label {
                            id: interestLabel
                            anchors.centerIn: parent
                            text: modelData.label
                            color: parent.chosen ? "white" : theme.palette.normal.baseText
                        }

                        MouseArea {
                            anchors.fill: parent
                            onClicked: page.toggleInterest(modelData.label)
                        }
                    }
                }
            }

            Label {
                width: parent.width
                visible: page.errorText !== ""
                text: page.errorText
                color: theme.palette.normal.negative
                wrapMode: Text.WordWrap
            }

            Button {
                width: parent.width
                text: page.firstRun ? "Create local account" : "Save"
                color: theme.palette.normal.positive
                enabled: !page.saving
                onClicked: page.save()
            }
        }
    }
}
