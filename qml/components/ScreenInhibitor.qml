import QtQuick 2.12
import QtSystemInfo 5.0

Item {
    id: inhibitor
    property bool keepAwake: false

    ScreenSaver {
        screenSaverEnabled: !inhibitor.keepAwake
    }
}
