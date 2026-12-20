pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick
import "." as Asset

Singleton {
    id: root

    property var snapshot: null
    property var pending: ({})
    property var failures: ({})
    property string error: ""
    property string sortOrder: "latest"

    readonly property int activeCount: root.snapshot?.activeCount ?? 0
    readonly property var projects: root.snapshot?.projects ?? ({})
    readonly property var paths: {
        const order = root.sortOrder === "latest" ? -1 : 1;
        return Object.keys(root.projects).sort((a, b) => (root.projects[a].last_seen - root.projects[b].last_seen) * order);
    }

    function statusRead(text) {
        const entries = JSON.parse(text).projects;
        if (!Array.isArray(entries))
            throw new Error("Missing project list");

        const projects = {};
        let activeCount = 0;
        let running = false;
        for (const entry of entries) {
            if (!entry.path?.startsWith("/") || typeof entry.name !== "string" || typeof entry.state !== "string" || !Number.isFinite(entry.last_seen))
                throw new Error("Invalid project details");
            if (typeof entry.paused !== "boolean" || typeof entry.running !== "boolean" || (entry.state === "due_in" && !Number.isFinite(entry.due_at)))
                throw new Error("Invalid cleanup state for " + entry.path);
            if (![null, "cleaned", "failed"].includes(entry.result) || (entry.exit_code !== null && !Number.isInteger(entry.exit_code)) || (entry.last_run !== null && !Number.isFinite(entry.last_run)))
                throw new Error("Invalid cleanup result for " + entry.path);
            if (entry.state === "cleaned")
                continue;
            projects[entry.path] = entry;
            if (entry.state === "in_use")
                activeCount++;
            if (entry.running)
                running = true;
        }
        return { projects, activeCount, running };
    }

    function refresh() {
        if (status.running)
            status.again = true;
        else
            status.running = true;
    }

    function failureDismiss(path) {
        if (!root.failures[path])
            return;
        const failures = Object.assign({}, root.failures);
        delete failures[path];
        root.failures = failures;
    }

    function run(command, path) {
        const project = root.projects[path];
        if (!project || project.running || root.pending[path] || (project.state === "missing" && command !== "forget"))
            return;
        root.failureDismiss(path);
        const job = action.createObject(root, { actionName: command, path });
        const pending = Object.assign({}, root.pending);
        pending[path] = job;
        root.pending = pending;
        job.running = true;
    }

    function openTerminal(path) {
        if (path)
            Quickshell.execDetached(["kitty", "--directory", path]);
    }

    function toggleSort() {
        root.sortOrder = root.sortOrder === "latest" ? "oldest" : "latest";
    }

    component ProjectCommand: Process {
        id: process

        signal finished(string failure)

        property string lastError: ""
        property var result: null

        stderr: SplitParser {
            onRead: line => {
                const message = line.trim();
                if (message)
                    process.lastError = message;
            }
        }
        onExited: (code, status) => {
            process.result = status !== 0 ? "Command interrupted" : code === 0 ? "" : process.lastError || "Exit code " + code;
        }
        onRunningChanged: {
            if (!running) {
                process.finished(process.result ?? "Could not start project-cleanup");
                process.result = null;
                process.lastError = "";
            }
        }
    }

    Component {
        id: action

        ProjectCommand {
            id: job

            required property string path
            required property string actionName
            property bool completed: false

            command: ["project-cleanup", job.actionName, job.path]

            onFinished: failure => {
                job.completed = true;
                if (failure) {
                    const failures = Object.assign({}, root.failures);
                    const verb = job.actionName === "now" ? "clean" : job.actionName;
                    failures[job.path] = "Could not " + verb + ": " + failure.replace(/^project-cleanup: /, "");
                    root.failures = failures;
                }
                root.refresh();
            }
        }
    }

    ProjectCommand {
        id: status

        property bool again: false

        command: ["project-cleanup", "status", "--json"]
        stdout: StdioCollector {
            id: output
        }

        onFinished: failure => {
            if (status.again) {
                status.again = false;
                root.refresh();
                return;
            }

            root.error = failure;
            if (!failure) {
                try {
                    root.snapshot = root.statusRead(output.text);
                } catch (error) {
                    root.error = error.message;
                }
            }
            if (root.error)
                root.snapshot = null;

            const pending = {};
            for (const path in root.pending) {
                const job = root.pending[path];
                if (!job.completed)
                    pending[path] = job;
                else
                    job.destroy();
            }
            root.pending = pending;
        }
    }

    Timer {
        interval: root.snapshot?.running || Object.keys(root.pending).length ? 3000 : 60000
        repeat: true
        running: Asset.Notifications.open
        triggeredOnStart: true
        onTriggered: {
            if (!status.running)
                root.refresh();
        }
    }
}
