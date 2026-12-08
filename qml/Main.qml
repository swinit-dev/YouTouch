import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import Lomiri.Content 1.3
import io.thp.pyotherside 1.4
import "components"

MainView {
    id: root
    readonly property string appVersion: "0.4.0"
    readonly property string appDescription: "The native YouTube app for Ubuntu Touch"
    applicationName: "yt.swinit-dev"
    automaticOrientation: true
    width: units.gu(45)
    height: units.gu(80)

    AppState {
        id: app
        py: backend
        stack: pageStack
        version: root.appVersion
        description: root.appDescription
        wide: root.width >= units.gu(90)
        playback: playback
    }

    PlaybackController {
        id: playback
        app: app
        py: backend
    }

    Shortcut {
        sequence: "Alt+Left"
        onActivated: {
            if (pageStack.depth > 1) {
                pageStack.pop();
            }
        }
    }

    Shortcut {
        sequence: "Ctrl+,"
        onActivated: app.openSettings()
    }

    property string lastLink: ""
    property double lastLinkTime: 0

    function linkFrom(text) {
        return /^https?:\/\//i.test(String(text)) ? String(text) : "";
    }

    function deliverLink(link) {
        var now = Date.now();
        if (link === root.lastLink && now - root.lastLinkTime < 3000) {
            return;
        }
        root.lastLink = link;
        root.lastLinkTime = now;
        app.receiveLink(link);
    }

    Connections {
        target: UriHandler
        onOpened: {
            for (var i = 0; i < uris.length; i++) {
                var link = root.linkFrom(uris[i]);
                if (link !== "") {
                    root.deliverLink(link);
                    return;
                }
            }
        }
    }

    Component.onCompleted: {
        var launchArgs = Qt.application.arguments;
        for (var i = launchArgs.length - 1; i >= 0; i--) {
            var link = root.linkFrom(launchArgs[i]);
            if (link !== "") {
                root.deliverLink(link);
                break;
            }
        }
    }

    Connections {
        target: ContentHub
        onShareRequested: {
            var text = "";
            for (var i = 0; i < transfer.items.length; i++) {
                var item = transfer.items[i];
                var candidate = String(item.url) !== "" ? String(item.url) : String(item.text);
                if (candidate !== "") {
                    text = candidate;
                    break;
                }
            }
            if (transfer.finalize) {
                transfer.finalize();
            }
            if (text !== "") {
                app.receiveLink(text);
            }
        }
    }

    Python {
        id: backend
        Component.onCompleted: {
            setHandler("download", function(videoId, state, percent, message) {
                app.setDownloadState(videoId, state, percent, message);
            });
            setHandler("job", function(jobId, reply) {
                app.jobFinished(jobId, reply);
            });
            setHandler("export", function(ok, value) {
                app.exportFinished(ok, value);
            });
            addImportPath(Qt.resolvedUrl("../src/"));
            importModule("backend", function() {
                call("backend.init", [], function() {
                    call("backend.settings_get", [], function(settings) {
                        app.applySettings(settings);
                        call("backend.profile_get", [], function(profile) {
                            app.applyProfile(profile);
                            pageStack.push(Qt.resolvedUrl("pages/MainShell.qml"), {app: app});
                            if (!profile.exists) {
                                app.openProfile(true);
                            }
                            app.ready = true;
                            app.consumePending();
                            call("backend.components_info", [], function(info) {
                                if (info.missing.length > 0) {
                                    PopupUtils.open(
                                        Qt.resolvedUrl("components/MissingComponentsDialog.qml"),
                                        root,
                                        {py: backend, missing: info.missing}
                                    );
                                } else {
                                    call("backend.warm_up", [], function() {});
                                }
                            });
                        });
                    });
                });
            });
        }
        onError: console.log("Python error: " + traceback)
    }

    PageStack {
        id: pageStack
    }

    MiniPlayer {
        app: app
        playback: playback
        anchors {
            right: parent.right
            rightMargin: units.gu(1)
            bottom: parent.bottom
            bottomMargin: pageStack.currentPage && pageStack.currentPage.objectName === "mainShell" ? units.gu(8) : units.gu(1)
        }
    }
}
