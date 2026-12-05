pragma Singleton

import Quickshell
import QtQuick
import "." as Asset

// Checklist with optional alarms, saved in reminders.json. An alarm sends a
// critical notification with Done and Later; the center marks the item due
// until it is checked or snoozed.
Singleton {
    id: root

    // { id, text, due (ms since epoch, 0 without alarm), fired, done }
    property var items: []

    // Due first, then upcoming by time, then the rest; done items last.
    readonly property var sorted: root.items.slice().sort((a, b) => {
        const rank = item => item.done ? 3 : item.fired ? 0 : item.due > 0 ? 1 : 2;
        return rank(a) - rank(b) || (a.due || 0) - (b.due || 0);
    })
    readonly property int pendingCount: root.items.filter(item => !item.done).length
    readonly property int dueCount: root.items.filter(item => !item.done && item.fired).length
    readonly property int doneCount: root.items.length - root.pendingCount

    // Splits a trailing time off the text: "stretch in 20m", "standup at
    // 9:30", "call 5pm", "pay rent tomorrow 10:00", "water plants tomorrow".
    function parse(input) {
        let text = input.trim();
        let due = 0;
        const relative = text.match(/^(.+?)\s+in\s+((?:\d+\s*[dhms][a-z]*\s*)+)$/i);
        if (relative) {
            const units = { d: 86400000, h: 3600000, m: 60000, s: 1000 };
            const part = /(\d+)\s*([dhms])/gi;
            let ms = 0;
            let match;
            while ((match = part.exec(relative[2])) !== null)
                ms += Number(match[1]) * units[match[2].toLowerCase()];
            return { text: relative[1], due: Date.now() + ms };
        }

        let hour = -1;
        let minute = 0;
        const time = text.match(/^(.+?)\s+(at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/i);
        if (time && (time[2] || time[4] || time[5])) {
            hour = Number(time[3]);
            minute = Number(time[4] ?? 0);
            if (time[5])
                hour = hour % 12 + (time[5].toLowerCase() === "pm" ? 12 : 0);
            text = time[1];
        }
        const tomorrow = text.match(/^(.+?)\s+tomorrow$/i);
        if (tomorrow) {
            text = tomorrow[1];
            if (hour < 0)
                hour = 9;
        }
        if (hour >= 0 && hour < 24 && minute < 60) {
            const date = new Date();
            date.setHours(hour, minute, 0, 0);
            if (tomorrow || date.getTime() <= Date.now())
                date.setDate(date.getDate() + 1);
            due = date.getTime();
        }
        return { text, due };
    }

    function add(input) {
        const parsed = root.parse(input);
        if (parsed.text === "")
            return;
        root.update(root.items.concat([{
            id: Date.now().toString(36) + Math.random().toString(36).slice(2, 6),
            text: parsed.text,
            due: parsed.due,
            fired: false,
            done: false
        }]));
    }

    function patch(id, change) {
        root.update(root.items.map(item => item.id === id ? Object.assign({}, item, change) : item));
    }

    function toggle(id) {
        const item = root.items.find(entry => entry.id === id);
        if (item)
            item.done ? root.patch(id, { done: false }) : root.complete(id);
    }

    function complete(id) {
        root.patch(id, { done: true });
        root.closeAlert(id);
    }

    function snooze(id, until) {
        root.patch(id, { due: until, fired: false, done: false });
        root.closeAlert(id);
    }

    function remove(id) {
        root.update(root.items.filter(item => item.id !== id));
        root.closeAlert(id);
    }

    function removeDone() {
        root.update(root.items.filter(item => !item.done));
    }

    function closeAlert(id) {
        Asset.Notifications.all.filter(n => Asset.Notifications.reminderOf(n) === id).forEach(n => Asset.Notifications.dismiss(n));
    }

    function update(items) {
        root.items = items;
        file.writeJson({ items });
        root.schedule();
    }

    // Wakes at the next alarm, but at least every minute: timers don't count
    // time spent suspended.
    function schedule() {
        const next = Math.min(...root.items.filter(item => !item.done && !item.fired && item.due > 0).map(item => item.due));
        if (!isFinite(next)) {
            alarm.stop();
            return;
        }
        alarm.interval = Math.max(0, Math.min(60000, next - Date.now()));
        alarm.restart();
    }

    function fire() {
        const now = Date.now();
        const due = root.items.filter(item => !item.done && !item.fired && item.due > 0 && item.due <= now);
        due.forEach(item => Quickshell.execDetached(["notify-send", "--app-name=Reminders", "--icon=alarm-symbolic", "--urgency=critical", "--hint=string:x-reminder:" + item.id, "--action=done=Done", "--action=later=Later", item.text]));
        if (due.length > 0)
            root.update(root.items.map(item => due.indexOf(item) >= 0 ? Object.assign({}, item, { fired: true }) : item));
        else
            root.schedule();
    }

    Component.onCompleted: {
        const data = file.readJson({});
        root.items = Array.isArray(data.items) ? data.items.filter(item => item && typeof item.text === "string") : [];
        root.fire();
    }

    Asset.StateFile {
        id: file
        name: "reminders.json"
    }

    Timer {
        id: alarm
        onTriggered: root.fire()
    }
}
