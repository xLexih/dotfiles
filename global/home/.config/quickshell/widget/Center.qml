pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Controls
import "../asset" as Asset

// Panel under the top-right dot: media, reminders, notifications and
// projects. One instance exists per screen; only the one the dot was clicked
// on is shown. A click outside the panel or Escape closes it.
PanelWindow {
    id: root

    required property var shellScreen

    readonly property bool opened: Asset.Notifications.open && Asset.Notifications.openScreen === root.shellScreen.name
    readonly property int padding: 14
    property bool pickingDnd: false

    screen: root.shellScreen
    visible: root.opened || panel.opacity > 0
    color: "transparent"
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    focusable: root.opened

    anchors {
        top: true
        right: true
        left: true
        bottom: true
    }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-center"
    WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onOpenedChanged: {
        root.pickingDnd = false;
        limits.visible = false;
    }

    // Catches clicks outside the panel; the panel's items sit on top.
    MouseArea {
        anchors.fill: parent
        enabled: root.opened
        onClicked: Asset.Notifications.close()
        onWheel: wheel => wheel.accepted = false
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.opened
        onActivated: Asset.Notifications.close()
    }

    Rectangle {
        id: panel

        x: parent.width - width - Asset.Theme.outline - 8
        y: Asset.Theme.outline + 18
        width: 380
        height: Math.min(header.height + flick.contentHeight + root.padding * 3 + Asset.Theme.frameWidth * 2, root.shellScreen.height - 120)
        radius: Asset.Theme.innerRadius + Asset.Theme.frameWidth
        color: Asset.Theme.frame
        opacity: root.opened ? 1 : 0
        transformOrigin: Item.TopRight
        scale: root.opened ? 1 : 0.96

        Behavior on opacity {
            NumberAnimation {
                duration: Asset.Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        Behavior on scale {
            NumberAnimation {
                duration: Asset.Theme.normal
                easing.type: Easing.OutCubic
            }
        }

        // Swallows clicks on the panel's empty parts.
        MouseArea {
            anchors.fill: parent
        }

        Rectangle {
            id: inner

            anchors.fill: parent
            anchors.margins: Asset.Theme.frameWidth
            radius: Asset.Theme.innerRadius
            color: Asset.Theme.panel
        }

        Column {
            id: header

            anchors.left: inner.left
            anchors.right: inner.right
            anchors.top: inner.top
            anchors.margins: root.padding
            spacing: 8

            Item {
                width: parent.width
                height: 34

                Column {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        text: Qt.formatDate(new Date(Asset.Time.now), "dddd")
                        color: Asset.Theme.text
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: Asset.NotificationRules.dnd ? "Silenced" + (Asset.NotificationRules.dndUntil > 0 ? " until " + Asset.Time.clock(Asset.NotificationRules.dndUntil) : "") : Qt.formatDate(new Date(Asset.Time.now), "d MMMM")
                        color: Asset.NotificationRules.dnd ? Asset.Theme.attention : Asset.Theme.muted
                        font.pixelSize: Asset.Theme.fontSmall
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter

                    IconButton {
                        icon: Asset.NotificationRules.dnd ? "notifications_paused" : "notifications"
                        tip: "Do not disturb"
                        color: Asset.NotificationRules.dnd ? Asset.Theme.attention : Asset.Theme.muted
                        size: 18
                        onClicked: root.pickingDnd = !root.pickingDnd
                    }

                    IconButton {
                        icon: "close"
                        tip: "Close"
                        size: 18
                        onClicked: Asset.Notifications.close()
                    }
                }
            }

            Row {
                visible: root.pickingDnd
                spacing: 6

                Repeater {
                    model: [
                        { label: "Off", until: () => 0, active: () => !Asset.NotificationRules.dnd },
                        { label: "1 hour", until: () => Date.now() + 3600000, active: () => false },
                        { label: "Until 8:00", until: () => Asset.Time.nextAt(8, 0), active: () => false },
                        { label: "On", until: () => -1, active: () => Asset.NotificationRules.dndUntil < 0 }
                    ]

                    delegate: Chip {
                        required property var modelData

                        text: modelData.label
                        active: modelData.active()
                        onClicked: {
                            Asset.NotificationRules.dndSet(modelData.until());
                            root.pickingDnd = false;
                        }
                    }
                }
            }

            NotificationUndo {
                width: parent.width
                visible: Asset.Notifications.pending.length > 0
            }

            MediaCard {
                width: parent.width
            }
        }

        Flickable {
            id: flick

            anchors.left: inner.left
            anchors.right: inner.right
            anchors.top: header.bottom
            anchors.bottom: inner.bottom
            anchors.leftMargin: root.padding
            anchors.rightMargin: root.padding
            anchors.topMargin: root.padding
            anchors.bottomMargin: root.padding
            contentHeight: sections.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            // Wheel notches glide instead of jumping: each notch retargets
            // the running animation, so fast scrolling accumulates.
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const from = glide.running ? glide.to : flick.contentY;
                    flick.cancelFlick();
                    glide.from = flick.contentY;
                    glide.to = Math.max(0, Math.min(flick.contentHeight - flick.height, from - event.angleDelta.y * 0.5));
                    glide.restart();
                }
            }

            NumberAnimation {
                id: glide

                target: flick
                property: "contentY"
                duration: 240
                easing.type: Easing.OutCubic
            }

            ScrollBar.vertical: ScrollBar {
                parent: inner
                x: inner.width - 8
                y: flick.y - inner.y
                height: flick.height
                visible: flick.contentHeight > flick.height

                contentItem: Rectangle {
                    implicitWidth: 4
                    radius: 2
                    color: Asset.Theme.border
                }
            }

            Column {
                id: sections

                width: flick.width
                spacing: 14

                Section {
                    width: parent.width
                    title: "Reminders"
                    icon: "checklist"
                    alert: Asset.Reminders.dueCount > 0
                    badge: Asset.Reminders.dueCount > 0 ? Asset.Reminders.dueCount + " due" : Asset.Reminders.pendingCount > 0 ? Asset.Reminders.pendingCount + "" : ""
                    actions: IconButton {
                        visible: Asset.Reminders.doneCount > 0
                        icon: "playlist_remove"
                        tip: "Remove done"
                        onClicked: Asset.Reminders.removeDone()
                    }

                    ReminderList {
                        width: parent.width
                    }
                }

                Section {
                    id: notifications

                    width: parent.width
                    title: "Notifications"
                    icon: "notifications"
                    badge: Asset.Notifications.count > 0 ? Asset.Notifications.count + "" : ""
                    actions: [
                        IconButton {
                            icon: "history"
                            tip: "History limits"
                            active: limits.visible
                            onClicked: {
                                notifications.collapsed = false;
                                limits.visible = !limits.visible;
                            }
                        },
                        IconButton {
                            visible: Asset.Notifications.count > 0
                            icon: "clear_all"
                            tip: "Clear all"
                            hoverColor: Asset.Theme.danger
                            onClicked: Asset.Notifications.dismissalStart(Asset.Notifications.listed)
                        }
                    ]

                    NotificationLimits {
                        id: limits
                        width: parent.width
                        visible: false
                    }

                    NotificationList {
                        width: parent.width
                    }
                }

                Section {
                    width: parent.width
                    title: "Projects"
                    icon: "deployed_code"
                    badge: Asset.Projects.activeCount > 0 ? Asset.Projects.activeCount + " in use" : ""
                    actions: IconButton {
                        icon: Asset.Projects.sortOrder === "latest" ? "arrow_downward" : "arrow_upward"
                        tip: Asset.Projects.sortOrder === "latest" ? "Latest activity first" : "Oldest activity first"
                        onClicked: Asset.Projects.toggleSort()
                    }

                    ProjectList {
                        width: parent.width
                    }
                }
            }
        }
    }
}
