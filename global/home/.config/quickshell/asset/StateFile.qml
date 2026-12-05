import Quickshell
import Quickshell.Io
import QtQuick

// A file in ~/.local/state/quickshell. The path doesn't depend on where the
// shell config lives, so the state survives rebuilds and test runs.
FileView {
    id: root

    required property string name

    // The parsed JSON object, or `fallback` while the file is missing or broken.
    function readJson(fallback) {
        try {
            const data = JSON.parse(root.text());
            return data !== null && typeof data === "object" ? data : fallback;
        } catch (error) {
            return fallback;
        }
    }

    function writeJson(data) {
        root.setText(JSON.stringify(data, null, 2) + "\n");
    }

    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/" + root.name
    blockLoading: true
    atomicWrites: true
    printErrors: false
}
