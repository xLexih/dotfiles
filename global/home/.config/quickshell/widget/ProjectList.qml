pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import "../asset" as Asset

// Projects registered with `project-cleanup` and their countdown. Click a
// row for a terminal there; hover it to postpone, pause, clean or forget.
Column {
    id: root

    spacing: 2

    Text {
        visible: Asset.Projects.sorted.length === 0
        text: Asset.Projects.error !== "" ? Asset.Projects.error : "No projects waiting for cleanup"
        color: Asset.Projects.error !== "" ? Asset.Theme.danger : Asset.Theme.muted
        font.pixelSize: Asset.Theme.fontBody
    }

    // Keyed by path: the list is polled, and rebuilt rows would lose hover.
    Repeater {
        model: ScriptModel {
            values: Asset.Projects.sorted.map(project => project.path)
        }

        delegate: Rectangle {
            id: row

            required property string modelData

            readonly property var project: Asset.Projects.projects.find(entry => entry.path === row.modelData) ?? { name: "", state: "missing" }
            readonly property string status: row.project.state
            readonly property bool paused: row.status === "paused"
            readonly property string stateText: ({
                    in_use: "in use",
                    due_in: Asset.Time.duration((row.project.due_at ?? 0) * 1000 - Asset.Time.now) + " left",
                    due: "due",
                    paused: "paused",
                    failed: "failed",
                    missing: "missing"
                })[row.status] ?? row.status
            readonly property color stateColor: ({
                    in_use: Asset.Theme.success,
                    due: Asset.Theme.warning,
                    failed: Asset.Theme.danger
                })[row.status] ?? Asset.Theme.muted

            width: root.width
            height: 30
            radius: Asset.Theme.radiusSmall
            color: rowHover.hovered ? Asset.Theme.hover : "transparent"

            HoverHandler {
                id: rowHover
            }

            MouseArea {
                anchors.fill: parent
                enabled: row.status !== "missing"
                cursorShape: Qt.PointingHandCursor
                onClicked: Asset.Projects.openTerminal(row.modelData)
            }

            Rectangle {
                id: dot

                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 4
                color: row.status === "in_use" ? Asset.Theme.success : "transparent"
                border.width: 1.5
                border.color: row.stateColor
            }

            Text {
                anchors.left: dot.right
                anchors.leftMargin: 10
                anchors.right: trailing.left
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: row.project.name
                color: row.paused ? Asset.Theme.muted : Asset.Theme.text
                font.pixelSize: Asset.Theme.fontBody
                elide: Text.ElideRight
            }

            Item {
                id: trailing

                anchors.right: parent.right
                anchors.rightMargin: 4
                anchors.verticalCenter: parent.verticalCenter
                width: rowHover.hovered ? buttons.implicitWidth : label.implicitWidth
                height: parent.height

                Row {
                    id: label

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !rowHover.hovered
                    spacing: 3

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.paused
                        text: "pause"
                        color: Asset.Theme.muted
                        font.family: Asset.Theme.iconFont
                        font.pixelSize: 12
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: row.stateText
                        color: row.stateColor
                        font.pixelSize: Asset.Theme.fontSmall
                    }
                }

                Row {
                    id: buttons

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: rowHover.hovered

                    IconButton {
                        visible: row.status !== "in_use" && row.status !== "missing"
                        icon: "snooze"
                        tip: "Postpone: restart the " + row.project.delay + " countdown"
                        size: 14
                        onClicked: Asset.Projects.run("postpone", row.modelData)
                    }

                    IconButton {
                        visible: row.status !== "missing"
                        icon: row.paused ? "play_circle" : "pause_circle"
                        tip: row.paused ? "Resume automatic cleanup" : "Pause automatic cleanup"
                        active: row.paused
                        size: 14
                        onClicked: Asset.Projects.run(row.paused ? "resume" : "pause", row.modelData)
                    }

                    IconButton {
                        visible: row.status !== "missing"
                        icon: "mop"
                        tip: "Clean now"
                        size: 14
                        onClicked: Asset.Projects.run("now", row.modelData)
                    }

                    IconButton {
                        icon: "close"
                        tip: "Forget (the .envrc registers it again)"
                        hoverColor: Asset.Theme.danger
                        size: 14
                        onClicked: Asset.Projects.run("forget", row.modelData)
                    }
                }
            }
        }
    }
}
