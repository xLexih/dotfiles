pragma ComponentBehavior: Bound

import QtQuick
import "../asset" as Asset

Column {
    id: root

    readonly property var settings: Asset.NotificationRules.settings

    spacing: 6
    bottomPadding: 6

    Repeater {
        model: [
            { label: "Keep latest", field: "count", choices: [25, 50, 100, 250] },
            { label: "Expire after", field: "days", choices: [1, 3, 7, 30] }
        ]

        delegate: Row {
            id: row

            required property var modelData
            readonly property bool days: modelData.field === "days"
            readonly property int value: root.settings[modelData.field]

            spacing: 6

            Text {
                width: 74
                height: 22
                verticalAlignment: Text.AlignVCenter
                text: row.modelData.label
                color: Asset.Theme.muted
                font.pixelSize: Asset.Theme.fontBody
            }

            Repeater {
                model: row.modelData.choices

                delegate: Chip {
                    required property int modelData

                    text: modelData + (row.days ? "d" : "")
                    active: row.value === modelData
                    onClicked: Asset.NotificationRules.limitsSet(row.days ? root.settings.count : modelData, row.days ? modelData : root.settings.days)
                }
            }
        }
    }
}
