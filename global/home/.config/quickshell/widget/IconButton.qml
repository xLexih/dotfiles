import QtQuick
import QtQuick.Controls
import "../asset" as Asset

// Material Symbols icon button with a themed tooltip.
Item {
    id: root

    property string icon
    property string tip
    property color color: Asset.Theme.muted
    property color hoverColor: Asset.Theme.accentBright
    // Highlights a toggle that is on (muted, snoozing, picking a time).
    property bool active: false
    property int size: 16
    readonly property bool hovered: mouse.containsMouse

    signal clicked

    implicitWidth: root.size + 8
    implicitHeight: root.size + 8
    opacity: root.enabled ? 1 : 0.35

    Text {
        anchors.centerIn: parent
        text: root.icon
        color: root.hovered ? root.hoverColor : root.active ? Asset.Theme.accent : root.color
        font.family: Asset.Theme.iconFont
        font.pixelSize: root.size

        Behavior on color {
            ColorAnimation {
                duration: Asset.Theme.fast
            }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }

    ToolTip {
        visible: root.hovered && root.tip !== ""
        delay: 500
        text: root.tip

        contentItem: Text {
            text: root.tip
            color: Asset.Theme.text
            font.pixelSize: Asset.Theme.fontSmall
        }

        background: Rectangle {
            radius: Asset.Theme.radiusSmall
            color: Asset.Theme.raised
            border.width: 1
            border.color: Asset.Theme.border
        }
    }
}
