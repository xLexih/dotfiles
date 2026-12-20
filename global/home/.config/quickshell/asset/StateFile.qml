import Quickshell
import Quickshell.Io
import QtQuick

FileView {
    id: root

    required property string name

    property bool readFailed: false

    function readJson(fallback) {
        const text = root.text();
        if (!root.loaded)
            return fallback;
        try {
            const data = JSON.parse(text);
            if (data === null || typeof data !== "object" || Array.isArray(data))
                throw new Error("Expected a JSON object");
            return data;
        } catch (error) {
            root.readFailed = true;
            console.error(root.path, error);
            return fallback;
        }
    }

    function writeJson(data) {
        if (root.readFailed)
            throw new Error("Refusing to overwrite unreadable state: " + root.path);
        root.setText(JSON.stringify(data, null, 2) + "\n");
    }

    path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state") + "/quickshell/" + root.name
    blockLoading: true
    atomicWrites: true
    printErrors: false
    onLoadFailed: error => {
        if (error !== FileViewError.FileNotFound) {
            root.readFailed = true;
            console.error(root.path, FileViewError.toString(error));
        }
    }
    onSaveFailed: error => console.error(root.path, FileViewError.toString(error))
}
