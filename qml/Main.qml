import QtQuick 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Popups 1.3
import io.thp.pyotherside 1.4

MainView {
    id: root
    applicationName: "yt.swinit-dev"
    automaticOrientation: true
    width: units.gu(45)
    height: units.gu(80)

    Python {
        id: py
        Component.onCompleted: {
            addImportPath(Qt.resolvedUrl("../src/"));
            importModule("backend", function() {
                call("backend.init", [], function() {
                    call("backend.components_info", [], function(info) {
                        if (info.missing.length > 0) {
                            PopupUtils.open(
                                Qt.resolvedUrl("components/MissingComponentsDialog.qml"),
                                root,
                                {py: py, missing: info.missing}
                            );
                        }
                    });
                });
                stack.push(Qt.resolvedUrl("pages/SearchPage.qml"), {py: py, stack: stack});
            });
        }
        onError: console.log("Python error: " + traceback)
    }

    PageStack {
        id: stack
    }
}
