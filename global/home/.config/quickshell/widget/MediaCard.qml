import Quickshell.Services.Mpris
import Quickshell.Widgets
import QtQuick
import QtQuick.Shapes
import "../asset" as Asset

// The playing MPRIS player, else the first one. Clicking the cover raises
// the player's window.
Rectangle {
    id: root

    readonly property var players: Mpris.players.values
    readonly property MprisPlayer player: root.players.find(player => player.isPlaying) ?? root.players[0] ?? null

    visible: root.player !== null
    implicitHeight: 56
    radius: Asset.Theme.radius
    color: Asset.Theme.raised

    ClippingRectangle {
        id: cover

        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 40
        height: 40
        radius: Asset.Theme.radiusSmall
        color: Asset.Theme.hover

        Text {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            text: "music_note"
            color: Asset.Theme.muted
            font.family: Asset.Theme.iconFont
            font.pixelSize: 20
        }

        Image {
            id: art

            anchors.fill: parent
            source: root.player?.trackArtUrl ?? ""
            sourceSize.width: 80
            sourceSize.height: 80
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.player?.canRaise ?? false
            cursorShape: Qt.PointingHandCursor
            onClicked: root.player.raise()
        }
    }

    Column {
        anchors.left: cover.right
        anchors.leftMargin: 10
        anchors.right: controls.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            width: parent.width
            text: root.player?.trackTitle || root.player?.identity || ""
            color: Asset.Theme.text
            font.pixelSize: Asset.Theme.fontTitle
            font.weight: Font.Medium
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            visible: text !== ""
            text: root.player?.trackArtist ?? ""
            color: Asset.Theme.muted
            font.pixelSize: Asset.Theme.fontSmall
            elide: Text.ElideRight
        }
    }

    Row {
        id: controls

        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "skip_previous"
            enabled: root.player?.canGoPrevious ?? false
            size: 18
            onClicked: root.player.previous()
        }

        // Play/pause: a solid accent disc, the card's main control.
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 30
            height: 30
            radius: 15
            color: playMouse.containsMouse ? Asset.Theme.accentBright : Asset.Theme.accent
            opacity: playMouse.enabled ? 1 : 0.35

            Behavior on color {
                ColorAnimation {
                    duration: Asset.Theme.fast
                }
            }

            // Drawn, not an icon glyph: the font's filled variant doesn't
            // render, and the outline play arrow looks off on a solid disc.
            Row {
                anchors.centerIn: parent
                visible: root.player?.isPlaying ?? false
                spacing: 4

                Repeater {
                    model: 2

                    Rectangle {
                        width: 3.5
                        height: 12
                        radius: 1.5
                        color: Asset.Theme.accentText
                    }
                }
            }

            Shape {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: 1.5
                visible: !(root.player?.isPlaying ?? false)
                width: 11
                height: 13
                preferredRendererType: Shape.CurveRenderer

                ShapePath {
                    fillColor: Asset.Theme.accentText
                    strokeColor: Asset.Theme.accentText
                    strokeWidth: 1.5
                    joinStyle: ShapePath.RoundJoin
                    startX: 0
                    startY: 0

                    PathLine { x: 11; y: 6.5 }
                    PathLine { x: 0; y: 13 }
                    PathLine { x: 0; y: 0 }
                }
            }

            MouseArea {
                id: playMouse

                anchors.fill: parent
                enabled: root.player?.canTogglePlaying ?? false
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.player.togglePlaying()
            }
        }

        IconButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "skip_next"
            enabled: root.player?.canGoNext ?? false
            size: 18
            onClicked: root.player.next()
        }
    }
}
