pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick
import "../asset" as Asset

// Popups in the top-right corner of the focused monitor. A toast leaves after
// 3 s; the bar along its bottom drains meanwhile and stops while the pointer
// is on it. Clicking hides it (the center keeps it). Critical and resident
// notifications stay until hidden.
PanelWindow {
    id: root

    required property var shellScreen

    readonly property bool focused: Hyprland.focusedMonitor?.name === root.shellScreen.name
    // Thinner than the center's frame: toasts are small and stack up.
    readonly property int frame: 2

    screen: root.shellScreen
    visible: root.focused && Asset.Notifications.toasts.length > 0
    color: "transparent"
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    implicitWidth: 360
    implicitHeight: Math.min(column.implicitHeight + 16, root.shellScreen.height * 0.7)

    anchors {
        top: true
        right: true
    }

    margins {
        top: Asset.Theme.outline + 18
        right: Asset.Theme.outline + 8
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-toast"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        item: column
    }

    Column {
        id: column

        width: parent.width
        spacing: 8

        add: Transition {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: Asset.Theme.normal
            }
            NumberAnimation {
                property: "x"
                from: 40
                to: 0
                duration: Asset.Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        move: Transition {
            NumberAnimation {
                property: "y"
                duration: Asset.Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        // ScriptModel keeps existing toasts (and their countdowns) when the
        // list changes; a plain array would rebuild every delegate.
        Repeater {
            model: ScriptModel {
                values: Asset.Notifications.toasts
            }

            delegate: Rectangle {
                id: toast

                required property var modelData

                readonly property bool sticky: modelData?.resident || Asset.Notifications.isCritical(modelData)
                property real remaining: 1

                width: column.width
                height: view.implicitHeight + 28 + root.frame * 2
                radius: Asset.Theme.innerRadius + root.frame
                color: Asset.Notifications.isCritical(modelData) ? Asset.Theme.danger : Asset.Theme.frame

                Rectangle {
                    id: inner

                    anchors.fill: parent
                    anchors.margins: root.frame
                    radius: Asset.Theme.innerRadius
                    color: Asset.Theme.panel
                }

                NumberAnimation on remaining {
                    from: 1
                    to: 0
                    duration: 3000
                    running: !toast.sticky
                    paused: running && (hover.hovered || view.picking)
                    onFinished: Asset.Notifications.hideToast(toast.modelData)
                }

                HoverHandler {
                    id: hover
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Asset.Notifications.hideToast(toast.modelData)
                }

                NotificationView {
                    id: view

                    anchors.left: inner.left
                    anchors.right: inner.right
                    anchors.top: inner.top
                    anchors.margins: 12
                    notification: toast.modelData
                    hovered: hover.hovered
                }

                // Countdown: a pill inside the bottom padding.
                Rectangle {
                    id: track

                    anchors.left: inner.left
                    anchors.right: inner.right
                    anchors.bottom: inner.bottom
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    anchors.bottomMargin: 6
                    visible: !toast.sticky
                    height: 3
                    radius: 1.5
                    color: Asset.Theme.alpha(Asset.Theme.border, 0.5)

                    Rectangle {
                        width: parent.width * toast.remaining
                        height: parent.height
                        radius: parent.radius
                        color: hover.hovered ? Asset.Theme.muted : Asset.Theme.accent

                        Behavior on color {
                            ColorAnimation {
                                duration: Asset.Theme.fast
                            }
                        }
                    }
                }
            }
        }
    }
}
