pragma Singleton

import Quickshell
import QtQuick
import "." as Asset
import "./reminders.mjs" as Schedule

Singleton {
    id: root

    property var items: []
    property var removed: []
    property real now: Date.now()
    readonly property var deliveries: new Map()

    readonly property var sorted: root.items.slice().sort((a, b) => {
        const rank = item => item.done ? 3 : root.isDue(item) ? 0 : item.due > 0 ? 1 : 2;
        return rank(a) - rank(b) || (a.due || 0) - (b.due || 0);
    })
    readonly property int pendingCount: root.items.filter(item => !item.done).length
    readonly property int dueCount: root.items.filter(item => root.isDue(item)).length
    readonly property int doneCount: root.items.length - root.pendingCount

    function isDue(item) {
        return !item.done && item.due > 0 && item.due <= root.now;
    }

    function parse(input) {
        return Schedule.parse(input, Date.now());
    }

    function add(input) {
        const parsed = root.parse(input);
        if (parsed.text === "")
            return;
        parsed.id = Date.now().toString(36) + Math.random().toString(36).slice(2, 8);
        parsed.done = false;
        root.update(root.items.concat([parsed]));
    }

    function change(id, apply) {
        const index = root.items.findIndex(item => item.id === id);
        if (index < 0)
            return;
        const items = root.items.slice();
        items[index] = apply(items[index]);
        root.closeAlert(id);
        root.update(items);
    }

    function toggle(id) {
        root.change(id, item => item.done ? Object.assign({}, item, { done: false }) : Schedule.complete(item, Date.now()));
    }

    function complete(id) {
        root.change(id, item => Schedule.complete(item, Date.now()));
    }

    function snooze(id, until) {
        root.change(id, item => Schedule.snooze(item, until));
    }

    function remove(id) {
        root.removeWhere(item => item.id === id);
    }

    function removeDone() {
        root.removeWhere(item => item.done);
    }

    function removeWhere(matches) {
        const removed = [];
        const kept = root.items.filter((item, index) => {
            if (!matches(item))
                return true;
            removed.push({ item, index });
            root.closeAlert(item.id);
            return false;
        });
        if (!removed.length)
            return;
        root.removed = removed;
        undoExpiry.restart();
        root.update(kept);
    }

    function undo() {
        const items = root.items.slice();
        root.removed.forEach(entry => items.splice(entry.index, 0, entry.item));
        root.removed = [];
        undoExpiry.stop();
        root.update(items);
    }

    function closeAlert(id) {
        root.deliveries.delete(id);
        Asset.Notifications.all.filter(n => Asset.Notifications.reminderOf(n) === id).forEach(n => Asset.Notifications.dismiss(n));
    }

    function update(items) {
        root.items = items;
        root.poll();
        file.writeJson({ items: root.items });
    }

    function acknowledge(id, token) {
        return Schedule.acknowledge(root.deliveries, id, token);
    }

    function send(item, token) {
        Quickshell.execDetached([
            "notify-send", "--app-name=Reminders", "--icon=alarm-symbolic", "--urgency=critical",
            "--hint=string:x-reminder:" + item.id, "--hint=string:x-reminder-token:" + token,
            "--action=done=Done", "--action=later=Later", "--", item.text
        ]);
    }

    function poll() {
        root.now = Date.now();
        const items = root.items.map(item => root.deliveries.has(item.id) ? item : Schedule.localize(item));
        if (items.some((item, index) => root.items[index] !== item))
            root.items = items;
        const next = Schedule.alertsPoll(root.items, root.deliveries, root.now, root.send);
        if (!isFinite(next)) {
            alarm.stop();
            return;
        }
        alarm.interval = Math.max(1, Math.min(60000, next - root.now));
        alarm.restart();
    }

    Component.onCompleted: {
        const data = file.readJson({});
        root.items = Schedule.restore(data.items);
        Qt.callLater(root.poll);
    }

    Asset.StateFile {
        id: file
        name: "reminders.json"
    }

    Timer {
        id: alarm
        onTriggered: root.poll()
    }

    Timer {
        id: undoExpiry
        interval: 8000
        onTriggered: root.removed = []
    }
}
