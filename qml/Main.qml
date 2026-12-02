import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import io.thp.pyotherside 1.4
import "components"

MainView {
    id: root
    applicationName: "yt.swinit-dev"
    automaticOrientation: true
    width: units.gu(45)
    height: units.gu(80)

    AppState {
        id: app
        py: backend
        stack: pageStack
    }

    Python {
        id: backend
        Component.onCompleted: {
            setHandler("download", function(videoId, state, percent, message) {
                app.setDownloadState(videoId, state, percent, message);
            });
            setHandler("export", function(ok, value) {
                app.exportFinished(ok, value);
            });
            addImportPath(Qt.resolvedUrl("../src/"));
            importModule("backend", function() {
                call("backend.init", [], function() {
                    call("backend.profile_get", [], function(profile) {
                        app.applyProfile(profile);
                        pageStack.push(Qt.resolvedUrl("pages/MainShell.qml"), {app: app});
                        if (!profile.exists) {
                            app.openProfile(true);
                        }
                        call("backend.components_info", [], function(info) {
                            if (info.missing.length > 0) {
                                PopupUtils.open(
                                    Qt.resolvedUrl("components/MissingComponentsDialog.qml"),
                                    root,
                                    {py: backend, missing: info.missing}
                                );
                            }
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
}
