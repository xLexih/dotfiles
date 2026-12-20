pragma ComponentBehavior: Bound

import Quickshell
import QtQuick
import QtQuick.Controls
import "../asset" as Asset
import "../asset/reminders.mjs" as Schedule

Column {
    id: root

    spacing: 2

    function timeLabel(item, due) {
        if (item.done || !item.due)
            return "";
        const remaining = item.due - Asset.Time.now;
        const time = due ? "due" : remaining < 3600000 ? "in " + Asset.Time.duration(remaining) : Asset.Time.clock(item.due);
        return item.repeat ? time + "  ·  " + Schedule.repeatLabel(item.repeat) : time;
    }

    Repeater {
        model: ScriptModel {
            values: Asset.Reminders.sorted.map(item => item.id)
        }

        delegate: Rectangle {
            id: row

            required property string modelData

            readonly property var item: Asset.Reminders.items.find(entry => entry.id === row.modelData) ?? { text: "", due: 0 }
            readonly property bool due: Asset.Reminders.isDue(row.item)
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
                    tip: row.item.done ? "Mark as pending" : row.item.repeat ? "Complete this occurrence" : "Done"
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
                    textFormat: Text.PlainText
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
                    width: rowHover.hovered ? buttons.implicitWidth : Math.min(when.implicitWidth, line.width * 0.55)
                    height: parent.height

                    Text {
                        id: when

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !rowHover.hovered
                        width: parent.width
                        text: root.timeLabel(row.item, row.due)
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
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
                            tip: row.item.repeat ? "Remove all occurrences" : "Remove"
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

    Item {
        width: parent.width
        height: undo.height + 6
        visible: Asset.Reminders.removed.length > 0

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: undo.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: Asset.Reminders.removed.length === 1 ? "Removed: " + Asset.Reminders.removed[0].item.text : Asset.Reminders.removed.length + " reminders removed"
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Asset.Theme.muted
            font.pixelSize: Asset.Theme.fontSmall
        }

        Chip {
            id: undo
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "Undo"
            icon: "undo"
            activeFocusOnTab: true
            active: activeFocus
            Accessible.role: Accessible.Button
            Accessible.name: "Undo reminder removal"
            Accessible.onPressAction: clicked()
            Keys.onSpacePressed: clicked()
            Keys.onReturnPressed: clicked()
            onClicked: Asset.Reminders.undo()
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
        placeholderText: "Add a reminder: standup weekdays at 9"
        placeholderTextColor: Asset.Theme.muted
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
        width: parent.width
        visible: input.parsed.due > 0 || input.activeFocus
        leftPadding: 10
        topPadding: 2
        spacing: 4

        Text {
            id: hintIcon
            anchors.verticalCenter: parent.verticalCenter
            text: input.parsed.repeat ? "repeat" : "alarm"
            color: input.parsed.due ? Asset.Theme.accent : Asset.Theme.muted
            font.family: Asset.Theme.iconFont
            font.pixelSize: 12
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: root.width - hintIcon.width - 24
            text: input.parsed.due ? root.timeLabel(input.parsed, false) + "  ·  " + input.parsed.text : "Try in 20m, daily at 9, weekdays at 9 or every 2h"
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: hintIcon.color
            font.pixelSize: Asset.Theme.fontSmall
        }
    }
}
