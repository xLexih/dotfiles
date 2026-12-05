pragma ComponentBehavior: Bound

import QtQuick
import "../asset" as Asset

// One key combination as keycaps: "Super" "Shift" "0–9". A row's later
// combinations start with "or".
Row {
    id: root

    // { mods: [string], keys: [string] }
    required property var combo
    property bool alternative: false

    spacing: 3

    Text {
        height: 20
        verticalAlignment: Text.AlignVCenter
        visible: root.alternative
        rightPadding: 3
        text: "or"
        color: Asset.Theme.muted
        font.pixelSize: Asset.Theme.fontSmall
    }

    Repeater {
        model: root.combo.mods.concat([root.combo.keys.join(" / ")])

        delegate: Rectangle {
            id: cap

            required property string modelData

            width: Math.max(20, label.implicitWidth + 12)
            height: 20
            radius: 5
            color: Asset.Theme.raised
            border.width: 1
            border.color: Asset.Theme.border

            Text {
                id: label

                anchors.centerIn: parent
                text: cap.modelData
                color: Asset.Theme.text
                font.pixelSize: Asset.Theme.fontSmall
                font.weight: Font.Medium
            }
        }
    }
}
