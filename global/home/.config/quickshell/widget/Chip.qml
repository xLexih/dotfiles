import QtQuick
import "../asset" as Asset

// Pill button: notification actions, snooze times, do-not-disturb modes.
Rectangle {
    id: root

    property string text
    property string icon
    property bool active: false

    signal clicked

    implicitWidth: row.implicitWidth + 18
    implicitHeight: 22
    radius: height / 2
    color: root.active ? Asset.Theme.accent : mouse.containsMouse ? Asset.Theme.hover : Asset.Theme.raised
    border.width: 1
    border.color: root.active ? Asset.Theme.accent : mouse.containsMouse ? Asset.Theme.accent : Asset.Theme.border

    Behavior on color {
        ColorAnimation {
            duration: Asset.Theme.fast
        }
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            text: root.icon
            color: label.color
            font.family: Asset.Theme.iconFont
            font.pixelSize: 13
        }

        Text {
            id: label

            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            color: root.active ? Asset.Theme.accentText : Asset.Theme.text
            font.pixelSize: Asset.Theme.fontSmall
            font.weight: Font.Medium
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
