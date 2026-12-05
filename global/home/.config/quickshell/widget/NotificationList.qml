pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Widgets
import QtQuick
import "../asset" as Asset

// Notifications grouped by app. A group shows its three newest; the rest
// fold behind "N more". Muted apps are listed at the top to unmute them.
Column {
    id: root

    property var expanded: ({})

    spacing: 10

    Flow {
        width: parent.width
        visible: Asset.Notifications.muted.length > 0
        spacing: 6

        Text {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: "Muted"
            color: Asset.Theme.muted
            font.pixelSize: Asset.Theme.fontSmall
        }

        Repeater {
            model: Asset.Notifications.muted

            delegate: Chip {
                required property string modelData

                icon: "notifications_off"
                text: modelData
                onClicked: Asset.Notifications.toggleMute(modelData)
            }
        }
    }

    Text {
        visible: Asset.Notifications.count === 0
        text: "Nothing new"
        color: Asset.Theme.muted
        font.pixelSize: Asset.Theme.fontBody
    }

    // Keyed by app name, so a group keeps its delegate (and hover state)
    // while its notifications change.
    Repeater {
        model: ScriptModel {
            values: Asset.Notifications.groups.map(group => group.app)
        }

        delegate: Column {
            id: group

            required property string modelData

            readonly property string app: modelData
            readonly property var items: Asset.Notifications.groups.find(entry => entry.app === group.app)?.items ?? []
            readonly property bool open: root.expanded[group.app] === true
            readonly property string iconSource: group.items.length > 0 ? Asset.Notifications.iconSource(group.items[0]) : ""

            width: root.width
            spacing: 2

            Item {
                width: parent.width
                height: 22

                HoverHandler {
                    id: headerHover
                }

                IconImage {
                    id: appIcon

                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    visible: group.iconSource !== "" && status === Image.Ready
                    implicitSize: 14
                    source: group.iconSource
                }

                Text {
                    anchors.left: appIcon.visible ? appIcon.right : parent.left
                    anchors.leftMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: group.app + (group.items.length > 1 ? "  ·  " + group.items.length : "")
                    color: Asset.Theme.muted
                    font.pixelSize: Asset.Theme.fontSmall
                    font.weight: Font.Medium
                    font.letterSpacing: 0.4
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: headerHover.hovered

                    IconButton {
                        icon: "notifications_off"
                        tip: "Mute " + group.app
                        size: 14
                        onClicked: Asset.Notifications.toggleMute(group.app)
                    }

                    IconButton {
                        icon: "clear_all"
                        tip: "Clear " + group.app
                        hoverColor: Asset.Theme.danger
                        size: 14
                        onClicked: Asset.Notifications.clearApp(group.app)
                    }
                }
            }

            Repeater {
                model: ScriptModel {
                    values: group.open ? group.items : group.items.slice(0, 3)
                }

                delegate: Rectangle {
                    id: row

                    required property var modelData

                    width: group.width
                    height: view.implicitHeight + 16
                    radius: Asset.Theme.radius
                    color: rowHover.hovered ? Asset.Theme.hover : "transparent"
                    opacity: Asset.Notifications.info(modelData).snoozed > 0 ? 0.6 : 1

                    Behavior on color {
                        ColorAnimation {
                            duration: Asset.Theme.fast
                        }
                    }

                    HoverHandler {
                        id: rowHover
                    }

                    // The body opens the sender (its default action).
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Asset.Notifications.invoke(row.modelData)
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.margins: 8
                        visible: Asset.Notifications.isCritical(row.modelData)
                        width: 2
                        radius: 1
                        color: Asset.Theme.danger
                    }

                    NotificationView {
                        id: view

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 14
                        anchors.rightMargin: 8
                        anchors.topMargin: 8
                        notification: row.modelData
                        hovered: rowHover.hovered
                        showApp: false
                        bodyLines: 4
                    }
                }
            }

            Text {
                visible: group.items.length > 3
                leftPadding: 14
                topPadding: 2
                text: group.open ? "Show less" : "Show " + (group.items.length - 3) + " more"
                color: moreMouse.containsMouse ? Asset.Theme.accentBright : Asset.Theme.accent
                font.pixelSize: Asset.Theme.fontSmall
                font.weight: Font.Medium

                MouseArea {
                    id: moreMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const expanded = Object.assign({}, root.expanded);
                        expanded[group.app] = !group.open;
                        root.expanded = expanded;
                    }
                }
            }
        }
    }
}
