pragma Singleton

import Quickshell
import QtQuick
import "." as Asset
import "NotificationPolicy.mjs" as Policy

Singleton {
    id: root

    property var settings: Policy.settingsRead({})
    readonly property var modes: Policy.modes
    readonly property var rules: root.settings.rules
    readonly property real dndUntil: root.settings.dndUntil
    readonly property bool dnd: root.dndUntil === -1 || root.dndUntil > Asset.Time.now

    signal ruleChanged(string app)
    signal limitsChanged

    function rule(app) {
        return root.rules.find(item => item.app === app) ?? { app, mode: "normal", until: 0 };
    }

    function save(change) {
        const next = Policy.settingsRead(Object.assign({}, root.settings, change));
        file.writeJson(next);
        root.settings = next;
    }

    function ruleSet(app, mode, until) {
        const rules = root.rules.filter(item => item.app !== app);
        rules.push({ app, mode, until });
        root.save({ rules });
        root.ruleChanged(app);
    }

    function limitsSet(count, days) {
        root.save({ count, days });
        root.limitsChanged();
    }

    function dndSet(until) {
        root.save({ dndUntil: until });
    }

    Component.onCompleted: {
        try {
            root.settings = Policy.settingsRead(file.readJson({}));
        } catch (error) {
            file.readFailed = true;
            console.error(file.path, error);
        }
    }

    Asset.StateFile {
        id: file
        name: "notifications.json"
    }

    Connections {
        target: Asset.Time

        function onNowChanged() {
            const now = Date.now();
            if (root.rules.some(rule => rule.until > 0 && rule.until <= now) || (root.dndUntil > 0 && root.dndUntil <= now))
                root.save({});
        }
    }
}
