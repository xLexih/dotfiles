import Quickshell
import QtQuick
import "../asset" as Asset

// Dot in the top-right corner of the frame. It pulses orange while
// notifications are unread or a reminder is due, and opens the center on the
// screen it sits on.
Item {
    id: root

    required property string screenName
    required property var tooltip

    readonly property bool attention: Asset.Notifications.unreadCount > 0 || Asset.Reminders.dueCount > 0
    readonly property bool openHere: Asset.Notifications.open && Asset.Notifications.openScreen === root.screenName
    readonly property int tooltipEdge: Edges.Left
    readonly property string tooltipText: {
        const parts = [];
        if (Asset.NotificationRules.dnd)
            parts.push("Do not disturb");
        if (Asset.Notifications.unreadCount > 0)
            parts.push(Asset.Notifications.unreadCount + " unread");
        else if (Asset.Notifications.count > 0)
            parts.push(Asset.Notifications.count + (Asset.Notifications.count === 1 ? " notification" : " notifications"));
        if (Asset.Reminders.dueCount > 0)
            parts.push(Asset.Reminders.dueCount + " reminder" + (Asset.Reminders.dueCount === 1 ? "" : "s") + " due");
        return parts.length > 0 ? parts.join(", ") : "Notifications";
    }

    implicitWidth: 20
    implicitHeight: 20

    Rectangle {
        id: dot

        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 2
        width: 8
        height: 8
        radius: 4
        color: root.attention ? Asset.Theme.attention : Asset.NotificationRules.dnd ? Asset.Theme.muted : root.openHere || Asset.Notifications.count > 0 ? Asset.Theme.accent : Asset.Theme.muted
        opacity: root.attention || root.openHere || Asset.Notifications.count > 0 ? 1 : 0.4

        SequentialAnimation on color {
            running: root.attention && !Asset.NotificationRules.dnd
            loops: Animation.Infinite

            ColorAnimation {
                to: Asset.Theme.attentionBright
                duration: 600
            }
            ColorAnimation {
                to: Asset.Theme.attention
                duration: 600
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Asset.Notifications.toggleOn(root.screenName)
        onContainsMouseChanged: containsMouse ? root.tooltip.show(root) : root.tooltip.hide(root)
    }
}
