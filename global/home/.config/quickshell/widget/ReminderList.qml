pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Controls
import "../asset" as Asset

// Checklist rows with their alarm time, and the input that adds them. A time
// at the end of the text sets an alarm; the line below the input shows it.
Column {
    id: root

    spacing: 2

    // Keyed by id, so a row keeps its delegate while the list is saved.
    Repeater {
        model: ScriptModel {
            values: Asset.Reminders.sorted.map(item => item.id)
        }

        delegate: Rectangle {
            id: row

            required property string modelData

            readonly property var item: Asset.Reminders.items.find(entry => entry.id === row.modelData) ?? { text: "", due: 0 }
            readonly property bool due: !item.done && item.fired
            property bool picking: false

            width: root.width
            height: line.height + (row.picking ? chips.height + 6 : 0) + 8
            radius: Asset.Theme.radiusSmall
            color: row.due ? Asset.Theme.alpha(Asset.Theme.attention, 0.12) : rowHover.hovered ? Asset.Theme.hover : "transparent"

            HoverHandler {
                id: rowHover
            }

            Item {
                id: line

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.topMargin: 4
                height: 22

                IconButton {
                    id: check

                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    icon: row.item.done ? "check_circle" : "radio_button_unchecked"
                    tip: row.item.done ? "Mark as pending" : "Done"
                    color: row.due ? Asset.Theme.attention : row.item.done ? Asset.Theme.muted : Asset.Theme.accent
                    onClicked: Asset.Reminders.toggle(row.modelData)
                }

                Text {
                    anchors.left: check.right
                    anchors.leftMargin: 4
                    anchors.right: trailing.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.item.text
                    color: row.item.done ? Asset.Theme.muted : Asset.Theme.text
                    font.pixelSize: Asset.Theme.fontBody
                    font.strikeout: row.item.done
                    elide: Text.ElideRight
                }

                Item {
                    id: trailing

                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    width: rowHover.hovered ? buttons.implicitWidth : when.implicitWidth
                    height: parent.height

                    Text {
                        id: when

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !rowHover.hovered
                        text: row.item.done || !(row.item.due > 0) ? "" : row.due ? "due" : row.item.due - Asset.Time.now < 3600000 ? "in " + Asset.Time.duration(row.item.due - Asset.Time.now) : Asset.Time.clock(row.item.due)
                        color: row.due ? Asset.Theme.attention : Asset.Theme.accent
                        font.pixelSize: Asset.Theme.fontSmall
                        font.weight: row.due ? Font.DemiBold : Font.Normal
                    }

                    Row {
                        id: buttons

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: rowHover.hovered

                        IconButton {
                            visible: !row.item.done
                            icon: row.item.due > 0 ? "snooze" : "alarm_add"
                            tip: row.item.due > 0 ? "Remind me later" : "Set an alarm"
                            active: row.picking
                            size: 14
                            onClicked: row.picking = !row.picking
                        }

                        IconButton {
                            icon: "close"
                            tip: "Remove"
                            hoverColor: Asset.Theme.danger
                            size: 14
                            onClicked: Asset.Reminders.remove(row.modelData)
                        }
                    }
                }
            }

            LaterChips {
                id: chips

                anchors.left: parent.left
                anchors.leftMargin: 32
                anchors.top: line.bottom
                anchors.topMargin: 4
                visible: row.picking
                onPicked: until => {
                    row.picking = false;
                    Asset.Reminders.snooze(row.modelData, until);
                }
            }
        }
    }

    TextField {
        id: input

        readonly property var parsed: Asset.Reminders.parse(input.text)

        width: parent.width
        topPadding: 6
        bottomPadding: 6
        leftPadding: 10
        rightPadding: 10
        placeholderText: "Add a reminder: call mom at 18:00"
        placeholderTextColor: Asset.Theme.alpha(Asset.Theme.muted, 0.7)
        color: Asset.Theme.text
        selectionColor: Asset.Theme.selection
        selectedTextColor: Asset.Theme.selectionText
        font.pixelSize: Asset.Theme.fontBody
        selectByMouse: true

        background: Rectangle {
            radius: Asset.Theme.radiusSmall
            color: Asset.Theme.input
            border.width: 1
            border.color: input.activeFocus ? Asset.Theme.focus : Asset.Theme.border
        }

        onAccepted: {
            Asset.Reminders.add(input.text);
            input.text = "";
        }
        Keys.onEscapePressed: event => {
            if (input.text === "") {
                event.accepted = false;
                return;
            }
            input.text = "";
        }
    }

    Row {
        visible: input.parsed.due > 0
        leftPadding: 10
        topPadding: 2
        spacing: 4

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "alarm"
            color: Asset.Theme.accent
            font.family: Asset.Theme.iconFont
            font.pixelSize: 12
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: Asset.Time.clock(input.parsed.due) + "  ·  " + input.parsed.text
            color: Asset.Theme.accent
            font.pixelSize: Asset.Theme.fontSmall
        }
    }
}
