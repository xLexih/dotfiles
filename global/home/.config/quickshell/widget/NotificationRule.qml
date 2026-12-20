pragma ComponentBehavior: Bound

import QtQuick
import "../asset" as Asset

Column {
    id: root

    required property string app
    readonly property var rule: Asset.NotificationRules.rule(root.app)

    signal picked

    spacing: 6

    Flow {
        width: parent.width
        spacing: 6

        Repeater {
            model: Asset.NotificationRules.modes

            delegate: Chip {
                required property var modelData

                text: modelData.label
                active: root.rule.mode === modelData.id
                onClicked: {
                    Asset.NotificationRules.ruleSet(root.app, modelData.id, 0);
                    root.picked();
                }
            }
        }
    }

    Flow {
        width: parent.width
        spacing: 6

        Text {
            height: 22
            verticalAlignment: Text.AlignVCenter
            text: "Mute"
            color: Asset.Theme.muted
            font.pixelSize: Asset.Theme.fontBody
        }

        Repeater {
            model: [
                { label: "15m", until: () => Date.now() + 15 * 60000 },
                { label: "1h", until: () => Date.now() + 3600000 },
                { label: "Tomorrow", until: () => Asset.Time.nextAt(9, 0, true) }
            ]

            delegate: Chip {
                required property var modelData

                text: modelData.label
                onClicked: {
                    Asset.NotificationRules.ruleSet(root.app, root.rule.mode, modelData.until());
                    root.picked();
                }
            }
        }

        Chip {
            visible: root.rule.until > 0
            text: "Unmute"
            onClicked: {
                Asset.NotificationRules.ruleSet(root.app, root.rule.mode, 0);
                root.picked();
            }
        }
    }
}
