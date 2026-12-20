pragma ComponentBehavior: Bound

import Quickshell.Widgets
import QtQuick
import QtQuick.Layouts
import "../asset" as Asset

// Content of one notification, shared by the toast and the center. The
// title row shows the app (toast) or the summary (center, where the group
// header names the app); while `hovered`, its age gives way to the actions.
Column {
    id: root

    required property var notification
    property bool hovered: false
    property bool showApp: true
    property int bodyLines: 3
    property bool picking: false
    property bool editingRule: false

    readonly property var n: root.notification
    readonly property var info: Asset.Notifications.info(root.n)
    readonly property bool listed: !root.info.toastOnly
    readonly property bool snoozed: root.info.snoozed > 0
    readonly property string iconSource: Asset.Notifications.iconSource(root.n)
    readonly property string summary: root.n?.summary || root.n?.appName || "Notification"
    readonly property var actions: Array.from(root.n?.actions ?? []).filter(action => action.identifier !== "default")

    spacing: 4

    Item {
        width: parent.width
        height: 20

        RowLayout {
            anchors.left: parent.left
            anchors.right: trailing.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            IconImage {
                visible: root.showApp && root.iconSource !== "" && status === Image.Ready
                implicitSize: 16
                source: root.showApp ? root.iconSource : ""
            }

            Text {
                Layout.fillWidth: true
                text: root.showApp ? (root.n?.appName || "Notification") : root.summary
                textFormat: Text.PlainText
                color: root.showApp ? Asset.Theme.muted : Asset.Theme.text
                font.pixelSize: root.showApp ? Asset.Theme.fontSmall : Asset.Theme.fontTitle
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }

        Item {
            id: trailing

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: root.hovered ? buttons.implicitWidth : stamp.implicitWidth
            height: parent.height

            Row {
                id: stamp

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.hovered
                spacing: 3

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.snoozed
                    text: "snooze"
                    color: Asset.Theme.accent
                    font.family: Asset.Theme.iconFont
                    font.pixelSize: 12
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.snoozed ? Asset.Time.clock(root.info.snoozed) : Asset.Time.age(root.info.at ?? Asset.Time.now)
                    color: root.snoozed ? Asset.Theme.accent : Asset.Theme.muted
                    font.pixelSize: Asset.Theme.fontSmall
                }
            }

            Row {
                id: buttons

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.hovered

                IconButton {
                    visible: root.listed
                    icon: "snooze"
                    tip: root.snoozed ? "Show now" : "Remind me later"
                    active: root.picking || root.snoozed
                    size: 14
                    onClicked: {
                        root.editingRule = false;
                        if (root.snoozed)
                            Asset.Notifications.present(root.n);
                        else
                            root.picking = !root.picking;
                    }
                }

                IconButton {
                    visible: root.showApp && root.listed
                    icon: "notifications"
                    tip: "Notification rules"
                    active: root.editingRule
                    size: 14
                    onClicked: {
                        root.picking = false;
                        root.editingRule = !root.editingRule;
                    }
                }

                IconButton {
                    icon: "close"
                    tip: "Dismiss"
                    hoverColor: Asset.Theme.danger
                    size: 14
                    onClicked: root.listed ? Asset.Notifications.dismissalStart([root.n]) : Asset.Notifications.dismiss(root.n)
                }
            }
        }
    }

    Text {
        width: parent.width
        visible: root.showApp
        text: root.summary
        textFormat: Text.PlainText
        color: Asset.Theme.text
        font.pixelSize: Asset.Theme.fontTitle
        font.weight: Font.DemiBold
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    Text {
        width: parent.width
        visible: text !== ""
        text: Asset.Notifications.safeBody(root.n?.body)
        textFormat: Text.StyledText
        color: Asset.Theme.muted
        linkColor: Asset.Theme.link
        font.pixelSize: Asset.Theme.fontBody
        wrapMode: Text.Wrap
        maximumLineCount: root.bodyLines
        elide: Text.ElideRight
        onLinkActivated: link => {
            if (link.startsWith("http://") || link.startsWith("https://"))
                Qt.openUrlExternally(link);
        }
    }

    Flow {
        width: parent.width
        visible: root.actions.length > 0
        spacing: 6
        topPadding: 2

        Repeater {
            model: root.actions

            delegate: Chip {
                required property var modelData

                text: modelData.text
                onClicked: Asset.Notifications.invoke(root.n, modelData)
            }
        }
    }

    Loader {
        width: parent.width
        active: root.editingRule
        visible: active
        sourceComponent: NotificationRule {
            app: root.n?.appName || "Notification"
            onPicked: root.editingRule = false
        }
    }

    LaterChips {
        visible: root.picking
        topPadding: 2
        onPicked: until => {
            root.picking = false;
            Asset.Notifications.snooze(root.n, until);
        }
    }
}
