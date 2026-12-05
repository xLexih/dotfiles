pragma ComponentBehavior: Bound

import QtQuick
import "../asset" as Asset

// "Remind me later" choices. Emits the chosen time in ms since epoch.
Row {
    id: root

    signal picked(real until)

    spacing: 6

    Repeater {
        model: [
            { label: "15m", until: () => Date.now() + 15 * 60000 },
            { label: "1h", until: () => Date.now() + 3600000 },
            { label: "3h", until: () => Date.now() + 3 * 3600000 },
            { label: "Tomorrow", until: () => Asset.Time.nextAt(9, 0) + (new Date().getHours() < 9 ? 86400000 : 0) }
        ]

        delegate: Chip {
            required property var modelData

            text: modelData.label
            onClicked: root.picked(modelData.until())
        }
    }
}
