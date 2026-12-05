pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "." as Asset

// Projects registered with `project-cleanup`. Only the center shows them, so
// the list is polled while it is open.
Singleton {
    id: root

    property var projects: []
    property string error: ""
    // "latest" lists the most recent activity first; "oldest" the reverse.
    property string sortOrder: "latest"

    // Cleaned projects are done; they come back once they are used again.
    readonly property var sorted: root.projects.filter(project => project.state !== "cleaned").sort((a, b) => (a.last_seen - b.last_seen) * (root.sortOrder === "latest" ? -1 : 1))
    readonly property int activeCount: root.projects.filter(project => project.state === "in_use").length

    function refresh() {
        if (!status.running)
            status.running = true;
    }

    // now | pause | resume | postpone | forget. The poll shows the result.
    function run(command, path) {
        if (!path)
            return;
        Quickshell.execDetached(["project-cleanup", command, path]);
    }

    function openTerminal(path) {
        if (path)
            Quickshell.execDetached(["kitty", "--directory", path]);
    }

    function toggleSort() {
        root.sortOrder = root.sortOrder === "latest" ? "oldest" : "latest";
    }

    Process {
        id: status

        command: ["project-cleanup", "status", "--json"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(this.text);
                    root.projects = Array.isArray(data.projects) ? data.projects : [];
                    root.error = "";
                } catch (error) {
                    root.error = "Cannot read project status";
                }
            }
        }
    }

    Timer {
        interval: 3000
        repeat: true
        running: Asset.Notifications.open
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
