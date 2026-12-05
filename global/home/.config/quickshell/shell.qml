import Quickshell
import QtQuick

Scope {
    Sidebar {}

    // Reloads happen on every config edit; log failures instead of showing
    // Quickshell's popup.
    Connections {
        target: Quickshell

        function onReloadCompleted() {
            Quickshell.inhibitReloadPopup();
        }

        function onReloadFailed(errorString) {
            console.error(errorString);
            Quickshell.inhibitReloadPopup();
        }
    }
}
