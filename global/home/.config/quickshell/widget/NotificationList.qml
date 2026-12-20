pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Widgets
import QtQuick
import "../asset" as Asset

Column {
    id: root

    property string editingApp: ""

    spacing: 10

    Text {
        visible: Asset.Notifications.count === 0 && !Asset.NotificationRules.rules.length
        text: "Nothing new"
        color: Asset.Theme.muted
        font.pixelSize: Asset.Theme.fontBody
    }

    // Keyed by app name, so a group keeps its delegate (and hover state)
    // while its notifications change.
    Repeater {
        model: ScriptModel {
            values: {
                const apps = Asset.Notifications.groups.map(group => group.app);
                return apps.concat(Asset.NotificationRules.rules.map(rule => rule.app).filter(app => !apps.includes(app)));
            }
        }

        delegate: Column {
            id: group

            required property string modelData

            readonly property string app: modelData
            readonly property var items: Asset.Notifications.groups.find(entry => entry.app === group.app)?.items ?? []
            readonly property var rule: Asset.NotificationRules.rule(group.app)
            readonly property bool editing: root.editingApp === group.app
            readonly property string status: {
                if (group.rule.until > 0)
                    return "Muted until " + Asset.Time.clock(group.rule.until);
                if (group.rule.mode === "normal")
                    return "";
                return Asset.NotificationRules.modes.find(mode => mode.id === group.rule.mode).label;
            }
            property bool open: false
            readonly property string iconSource: group.items.length > 0 ? Asset.Notifications.iconSource(group.items[0]) : ""

            width: root.width
            spacing: 2

            Item {
                width: parent.width
                height: 22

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
                    anchors.right: tools.left
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    text: group.app + (group.items.length > 1 ? "  ·  " + group.items.length : "")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Asset.Theme.muted
                    font.pixelSize: Asset.Theme.fontSmall
                    font.weight: Font.Medium
                    font.letterSpacing: 0.4
                }

                Row {
                    id: tools

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: text !== ""
                        text: group.status
                        color: Asset.Theme.accent
                        font.pixelSize: Asset.Theme.fontSmall
                    }

                    IconButton {
                        icon: group.rule.until > 0 || group.rule.mode === "silent" ? "notifications_off" : "notifications"
                        tip: "Notification rules"
                        active: group.editing
                        size: 14
                        onClicked: root.editingApp = group.editing ? "" : group.app
                    }

                    IconButton {
                        visible: group.items.length > 0
                        icon: "clear_all"
                        tip: "Clear app notifications"
                        hoverColor: Asset.Theme.danger
                        size: 14
                        onClicked: Asset.Notifications.dismissalStart(group.items)
                    }
                }
            }

            Loader {
                width: parent.width
                active: group.editing
                visible: active
                sourceComponent: NotificationRule {
                    app: group.app
                    topPadding: 4
                    bottomPadding: 6
                    onPicked: root.editingApp = ""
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
                    onClicked: group.open = !group.open
                }
            }
        }
    }
}
