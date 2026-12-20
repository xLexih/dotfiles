pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import "../asset" as Asset

Column {
    id: root

    spacing: 2

    component ActionButton: IconButton {
        activeFocusOnTab: true
        active: activeFocus
        Accessible.role: Accessible.Button
        Accessible.name: tip
        Accessible.onPressAction: clicked()
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
    }

    component Failure: Item {
        id: feedback

        property alias message: detail.text
        property alias icon: button.icon
        property alias tip: button.tip

        signal clicked

        width: root.width
        height: Math.max(detail.implicitHeight, button.height)

        Text {
            id: detail

            anchors.left: parent.left
            anchors.right: button.left
            anchors.rightMargin: Asset.Theme.gap
            anchors.verticalCenter: parent.verticalCenter
            color: Asset.Theme.danger
            font.pixelSize: Asset.Theme.fontBody
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }

        ActionButton {
            id: button

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            onClicked: feedback.clicked()
        }
    }

    Failure {
        visible: Asset.Projects.error !== ""
        message: "Cannot load projects: " + Asset.Projects.error
        icon: "refresh"
        tip: "Reload projects"
        onClicked: Asset.Projects.refresh()
    }

    Repeater {
        model: Object.keys(Asset.Projects.failures)

        delegate: Failure {
            required property string modelData

            message: modelData + ": " + Asset.Projects.failures[modelData]
            icon: "close"
            tip: "Dismiss error"
            onClicked: Asset.Projects.failureDismiss(modelData)
        }
    }

    Text {
        visible: !Asset.Projects.error && Asset.Projects.paths.length === 0
        text: Asset.Projects.snapshot ? "No projects waiting for cleanup" : "Loading projects…"
        color: Asset.Theme.muted
        font.pixelSize: Asset.Theme.fontBody
    }

    Repeater {
        model: ScriptModel {
            values: Asset.Projects.paths
        }

        delegate: FocusScope {
            id: row

            required property string modelData

            readonly property var project: Asset.Projects.projects[row.modelData]
            readonly property string status: row.project?.state ?? ""
            readonly property bool paused: row.project?.paused ?? false
            readonly property bool running: row.project?.running ?? false
            readonly property var pending: Asset.Projects.pending[row.modelData]
            readonly property bool missing: row.status === "missing"
            readonly property bool failed: row.project?.result === "failed"
            readonly property string activity: {
                if (row.pending?.completed)
                    return "updating…";
                if (row.running)
                    return "cleaning…";
                if (row.pending) {
                    return ({
                            now: "cleanup requested…",
                            pause: "pausing…",
                            resume: "resuming…",
                            postpone: "postponing…",
                            forget: "forgetting…"
                        })[row.pending.actionName];
                }
                switch (row.status) {
                case "in_use":
                    return "in use";
                case "due_in":
                    return Asset.Time.duration(row.project.due_at * 1000 - Asset.Time.now) + " left";
                case "failed":
                    return row.failed ? "" : "failed";
                default:
                    return row.status;
                }
            }
            readonly property string stateText: row.paused && !row.pending && row.activity !== "paused" ? row.activity + " · paused" : row.activity
            readonly property color stateColor: {
                if (row.running || row.pending)
                    return Asset.Theme.accent;
                if (row.status === "in_use")
                    return Asset.Theme.success;
                if (row.status === "failed")
                    return Asset.Theme.danger;
                return row.status === "due" ? Asset.Theme.warning : Asset.Theme.muted;
            }

            width: root.width
            height: 30 + (failure.visible ? failure.implicitHeight + 3 : 0)
            activeFocusOnTab: true
            Accessible.name: row.project?.name + ", " + row.stateText
            Keys.onReturnPressed: {
                if (!row.missing && !row.pending)
                    Asset.Projects.openTerminal(row.modelData);
            }

            Rectangle {
                anchors.fill: parent
                radius: Asset.Theme.radiusSmall
                color: rowHover.hovered || row.activeFocus ? Asset.Theme.hover : "transparent"
                border.width: row.activeFocus ? 1 : 0
                border.color: Asset.Theme.focus
            }

            HoverHandler {
                id: rowHover
            }

            MouseArea {
                anchors.fill: parent
                enabled: !row.missing && !row.pending
                cursorShape: Qt.PointingHandCursor
                onClicked: Asset.Projects.openTerminal(row.modelData)
            }

            Rectangle {
                id: dot

                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: title.verticalCenter
                width: 7
                height: 7
                radius: 4
                color: row.status === "in_use" ? Asset.Theme.success : "transparent"
                border.width: 1.5
                border.color: row.stateColor
            }

            Text {
                id: title

                anchors.left: dot.right
                anchors.leftMargin: 10
                anchors.right: label.left
                anchors.rightMargin: Asset.Theme.gap
                height: 30
                verticalAlignment: Text.AlignVCenter
                text: row.project?.name ?? ""
                textFormat: Text.PlainText
                color: row.paused ? Asset.Theme.muted : Asset.Theme.text
                font.pixelSize: Asset.Theme.fontBody
                elide: Text.ElideRight
            }

            Text {
                id: failure

                anchors.left: title.left
                anchors.right: parent.right
                anchors.top: title.bottom
                anchors.topMargin: -3
                visible: row.failed
                text: {
                    if (!row.failed)
                        return "";
                    const code = row.project.exit_code;
                    const at = row.project.last_run;
                    const reason = code === null ? "" : " (exit " + code + ")";
                    const time = at === null ? "" : " · " + Asset.Time.clock(at * 1000);
                    return "Last cleanup failed" + reason + time;
                }
                color: Asset.Theme.danger
                font.pixelSize: Asset.Theme.fontSmall
                wrapMode: Text.Wrap
            }

            Text {
                id: label

                anchors.right: buttons.left
                anchors.rightMargin: buttons.visible ? 6 : 0
                anchors.verticalCenter: title.verticalCenter
                text: row.stateText
                color: row.stateColor
                font.pixelSize: Asset.Theme.fontSmall
            }

            Row {
                id: buttons

                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: title.verticalCenter
                visible: (rowHover.hovered || row.activeFocus) && !row.running && !row.pending
                width: visible ? implicitWidth : 0

                ActionButton {
                    visible: !row.missing && row.status !== "in_use" && !row.paused
                    icon: "snooze"
                    tip: "Postpone: restart the " + row.project?.delay + " countdown"
                    onClicked: Asset.Projects.run("postpone", row.modelData)
                }

                ActionButton {
                    visible: !row.missing
                    icon: row.paused ? "play_circle" : "pause_circle"
                    tip: row.paused ? "Resume automatic cleanup" : "Pause automatic cleanup"
                    active: row.paused || activeFocus
                    onClicked: Asset.Projects.run(row.paused ? "resume" : "pause", row.modelData)
                }

                ActionButton {
                    visible: !row.missing
                    icon: "mop"
                    tip: row.paused ? "Clean now and keep automatic cleanup paused" : "Clean now"
                    onClicked: Asset.Projects.run("now", row.modelData)
                }

                ActionButton {
                    icon: "close"
                    tip: row.missing ? "Forget missing project" : "Forget until .envrc registers this project again"
                    hoverColor: Asset.Theme.danger
                    onClicked: Asset.Projects.run("forget", row.modelData)
                }
            }
        }
    }
}
