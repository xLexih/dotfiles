import QtQuick
import "../asset" as Asset

Rectangle {
    id: root

    readonly property int count: Asset.Notifications.pending.length

    implicitHeight: 34
    color: Asset.Theme.raised
    radius: Asset.Theme.radius

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: root.count === 1 ? "Notification dismissed" : root.count + " notifications dismissed"
        color: Asset.Theme.text
        font.pixelSize: Asset.Theme.fontBody
    }

    Chip {
        anchors.right: parent.right
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: "Undo"
        icon: "undo"
        active: true
        onClicked: Asset.Notifications.undo()
    }
}
