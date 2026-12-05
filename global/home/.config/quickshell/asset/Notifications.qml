pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick
import "." as Asset

// Owns the freedesktop notification server and the center's state. Every
// notification is tracked (an untracked one is destroyed at once); transient
// ones and reminder alerts only toast and are dismissed with their toast.
Singleton {
    id: root

    readonly property var all: server.trackedNotifications.values
    readonly property var listed: root.all.filter(n => !root.info(n).toastOnly)
    readonly property int count: root.listed.length
    readonly property int unreadCount: root.listed.filter(n => root.unread[n.id]).length
    readonly property bool anySnoozed: root.listed.some(n => root.info(n).snoozed > 0)

    // Listed notifications by app, newest activity first.
    readonly property var groups: {
        const byApp = {};
        const order = [];
        root.listed.slice().sort((a, b) => root.info(b).at - root.info(a).at).forEach(n => {
            const app = n.appName || "Notification";
            if (!byApp[app]) {
                byApp[app] = [];
                order.push(app);
            }
            byApp[app].push(n);
        });
        return order.map(app => ({ app, items: byApp[app] }));
    }

    property var toasts: []
    // Per-notification state by id: `at` (arrival), `snoozed` (back at),
    // `toastOnly` (never listed). `unread` marks arrivals the center hasn't
    // shown yet.
    property var meta: ({})
    property var unread: ({})
    property bool open: false
    property string openScreen: ""

    // Saved in notifications.json.
    property var muted: []
    // 0: off, -1: until turned off, else the end in ms since epoch.
    property real dndUntil: 0
    readonly property bool dnd: root.dndUntil < 0 || root.dndUntil > Asset.Time.now

    function info(n) {
        return n ? root.meta[n.id] ?? {} : {};
    }

    function setInfo(n, patch) {
        const meta = Object.assign({}, root.meta);
        meta[n.id] = Object.assign({}, meta[n.id], patch);
        root.meta = meta;
    }

    function setUnread(n, value) {
        const unread = Object.assign({}, root.unread);
        if (value)
            unread[n.id] = true;
        else
            delete unread[n.id];
        root.unread = unread;
    }

    function isCritical(n) {
        return n?.urgency === NotificationUrgency.Critical;
    }

    function reminderOf(n) {
        return n.hints?.["x-reminder"] ?? "";
    }

    function isMuted(app) {
        return root.muted.indexOf(app) >= 0;
    }

    function toggleMute(app) {
        if (root.isMuted(app)) {
            root.muted = root.muted.filter(item => item !== app);
        } else {
            root.muted = root.muted.concat([app]);
            root.listed.filter(n => n.appName === app).forEach(n => root.setUnread(n, false));
            root.setToasts(root.toasts.filter(n => n.appName !== app));
        }
        root.save();
    }

    function setDnd(until) {
        root.dndUntil = until;
        if (root.dnd)
            root.setToasts(root.toasts.filter(n => root.isCritical(n)));
        root.save();
    }

    // Toast-only notifications have nowhere else to go once their toast is
    // gone, so they are dismissed with it.
    function setToasts(list) {
        const dropped = root.toasts.filter(n => list.indexOf(n) < 0);
        root.toasts = list;
        dropped.filter(n => root.info(n).toastOnly).forEach(n => root.dismiss(n));
    }

    function showToast(n) {
        root.setToasts(root.toasts.filter(item => item !== n).concat([n]).slice(-4));
    }

    function hideToast(n) {
        root.setToasts(root.toasts.filter(item => item !== n));
    }

    function dismiss(n) {
        // The sender can close a notification before this round-trip.
        if (n && n.tracked)
            n.dismiss();
    }

    function clearAll() {
        root.listed.slice().forEach(n => root.dismiss(n));
    }

    function clearApp(app) {
        root.listed.filter(n => (n.appName || "Notification") === app).forEach(n => root.dismiss(n));
    }

    function snooze(n, until) {
        root.setInfo(n, { snoozed: until });
        root.setUnread(n, false);
        root.hideToast(n);
    }

    function unsnooze(n) {
        root.setInfo(n, { snoozed: 0 });
    }

    // The default action, else the first one. Quickshell dismisses the
    // notification after an action unless it is resident.
    function invoke(n, action) {
        const reminder = root.reminderOf(n);
        if (reminder !== "") {
            if (action?.identifier === "later")
                Asset.Reminders.snooze(reminder, Date.now() + 10 * 60000);
            else if (action?.identifier === "done")
                Asset.Reminders.complete(reminder);
            root.dismiss(n);
            return;
        }
        const actions = Array.from(n.actions ?? []);
        const chosen = action ?? actions.find(item => item.identifier === "default") ?? actions[0];
        if (chosen)
            chosen.invoke();
    }

    function openOn(screenName) {
        root.openScreen = screenName;
        root.open = true;
        root.unread = {};
        root.setToasts(root.toasts.filter(n => root.info(n).toastOnly));
    }

    function close() {
        root.open = false;
    }

    function toggleOn(screenName) {
        if (root.open && root.openScreen === screenName)
            root.close();
        else
            root.openOn(screenName);
    }

    // The freedesktop body allows a small subset of HTML. Image tags can
    // reference files, so drop them before the text is rendered.
    function safeBody(body) {
        return (body ?? "").replace(/<img\b[^>]*>/gi, "");
    }

    function iconSource(n) {
        const icon = n?.appIcon ?? "";
        if (icon === "")
            return "";
        return icon.startsWith("/") ? "file://" + icon : Quickshell.iconPath(icon, true);
    }

    function save() {
        settings.writeJson({ muted: root.muted, dndUntil: root.dndUntil });
    }

    Component.onCompleted: {
        const data = settings.readJson({});
        root.muted = Array.isArray(data.muted) ? data.muted : [];
        root.dndUntil = typeof data.dndUntil === "number" ? data.dndUntil : 0;
        // Toast-only notifications kept over a reload lost their toast with
        // the old engine; nothing could show or close them any more.
        Qt.callLater(() => root.all.filter(n => n.transient || root.reminderOf(n) !== "").forEach(n => root.dismiss(n)));
    }

    Asset.StateFile {
        id: settings
        name: "notifications.json"
    }

    // Arrival times and unread marks survive config reloads, like the
    // notifications themselves (keepOnReload). JS objects can't cross the
    // reload into the new engine, so they travel as JSON.
    PersistentProperties {
        id: session

        reloadableId: "notifications"

        property string meta: "{}"
        property string unread: "{}"

        onReloaded: {
            root.meta = JSON.parse(session.meta);
            root.unread = JSON.parse(session.unread);
        }
    }

    onMetaChanged: session.meta = JSON.stringify(root.meta)
    onUnreadChanged: session.unread = JSON.stringify(root.unread)

    NotificationServer {
        id: server

        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        actionsSupported: true
        imageSupported: false
        inlineReplySupported: false
        persistenceSupported: true

        onNotification: n => {
            n.tracked = true;
            if (n.lastGeneration)
                return;
            const reminder = root.reminderOf(n) !== "";
            const toastOnly = n.transient || reminder;
            const muted = !reminder && root.isMuted(n.appName);
            root.setInfo(n, { at: Date.now(), toastOnly });
            if (!toastOnly && !muted && !root.open)
                root.setUnread(n, true);
            const quiet = muted || (root.dnd && !root.isCritical(n)) || (root.open && !toastOnly);
            if (!quiet)
                root.showToast(n);
            else if (toastOnly)
                root.dismiss(n);
        }
    }

    // Forget state of closed notifications. Their objects are destroyed, so
    // the toast list must not keep them.
    Connections {
        target: server.trackedNotifications

        function onValuesChanged() {
            const alive = {};
            root.all.forEach(n => alive[n.id] = true);
            const keep = source => {
                const kept = {};
                for (const id in source) {
                    if (alive[id])
                        kept[id] = source[id];
                }
                return kept;
            };
            root.meta = keep(root.meta);
            root.unread = keep(root.unread);
            root.toasts = root.toasts.filter(n => root.all.indexOf(n) >= 0);
        }
    }

    // Snoozed notifications come back as unread and toast again.
    Timer {
        interval: 15000
        repeat: true
        running: root.anySnoozed
        onTriggered: {
            const now = Date.now();
            root.listed.filter(n => root.info(n).snoozed > 0 && root.info(n).snoozed <= now).forEach(n => {
                root.unsnooze(n);
                root.setUnread(n, true);
                if (!root.dnd || root.isCritical(n))
                    root.showToast(n);
            });
        }
    }

    IpcHandler {
        target: "center"

        function toggle(): void {
            root.toggleOn(Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? "");
        }

        function close(): void {
            root.close();
        }

        function clear(): void {
            root.clearAll();
        }

        // on | off | toggle | 1h | morning
        function dnd(mode: string): void {
            const until = {
                on: -1,
                off: 0,
                toggle: root.dnd ? 0 : -1,
                "1h": Date.now() + 3600000,
                morning: Asset.Time.nextAt(8, 0)
            }[mode];
            if (until !== undefined)
                root.setDnd(until);
        }

        function remind(text: string): void {
            Asset.Reminders.add(text);
        }
    }
}
