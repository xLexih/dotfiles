import QtQuick
import "../asset" as Asset

// Collapsible block of the center. Clicking the header folds the body; the
// header keeps its count and its actions visible either way.
Column {
    id: root

    property string title
    property string icon
    property string badge
    property bool alert: false
    property bool collapsed: false
    property alias actions: actionRow.data
    default property alias content: body.data

    spacing: 6

    Item {
        width: parent.width
        height: 26

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.collapsed = !root.collapsed
        }

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.icon
                color: root.alert ? Asset.Theme.attention : Asset.Theme.accent
                font.family: Asset.Theme.iconFont
                font.pixelSize: 16
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.title
                color: Asset.Theme.text
                font.pixelSize: Asset.Theme.fontTitle
                font.weight: Font.DemiBold
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.badge !== ""
                width: badgeText.implicitWidth + 10
                height: 16
                radius: 8
                color: root.alert ? Asset.Theme.attention : Asset.Theme.raised

                Text {
                    id: badgeText

                    anchors.centerIn: parent
                    text: root.badge
                    color: root.alert ? "#1c1300" : Asset.Theme.muted
                    font.pixelSize: Asset.Theme.fontSmall
                    font.weight: Font.Medium
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "expand_more"
                color: Asset.Theme.muted
                font.family: Asset.Theme.iconFont
                font.pixelSize: 16
                rotation: root.collapsed ? -90 : 0

                Behavior on rotation {
                    NumberAnimation {
                        duration: Asset.Theme.fast
                    }
                }
            }
        }

        Row {
            id: actionRow

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2
        }
    }

    Column {
        id: body

        width: parent.width
        spacing: 2
        visible: !root.collapsed
    }
}
