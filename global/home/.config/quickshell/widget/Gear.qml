pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.VectorImage
import "../asset" as Asset

// Theme gear. It spins up while hovered and coasts down after, tinting from
// `fromColor` to `toColor` with its speed. The tick only runs while it moves.
Item {
    id: root

    property color fromColor: Asset.Theme.border
    property color toColor: Asset.Theme.accentBright

    readonly property real maxSpeed: 18
    property real speed: 0
    property int hoverTicks: 0

    width: 32
    height: 32

    HoverHandler {
        id: hover
    }

    // 10 ticks (160 ms) of hover before it starts, so passing over it doesn't.
    Timer {
        interval: 16
        repeat: true
        running: hover.hovered || root.speed > 0
        onTriggered: {
            root.hoverTicks = hover.hovered ? root.hoverTicks + 1 : 0;
            if (root.hoverTicks >= 10)
                root.speed = Math.min(root.speed + 0.8, root.maxSpeed);
            else if (!hover.hovered)
                root.speed = Math.max(root.speed - 0.3, 0);
            image.rotation = (image.rotation + root.speed) % 360;
        }
    }

    VectorImage {
        id: image

        anchors.fill: parent
        source: Qt.resolvedUrl("../asset/Gear_Icon.svg")
        preferredRendererType: VectorImage.CurveRenderer

        layer.enabled: true
        layer.effect: MultiEffect {
            colorization: 1.0
            colorizationColor: Qt.tint(root.fromColor, Asset.Theme.alpha(root.toColor, root.speed / root.maxSpeed))
        }
    }
}
