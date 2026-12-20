pragma Singleton

import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications
import QtQuick
import "." as Asset
import "NotificationPolicy.mjs" as Policy

Singleton {
    id: root

    readonly property var all: server.trackedNotifications.values
    readonly property var listed: root.all.filter(n => !root.info(n).toastOnly && !root.info(n).dismissedUntil)
        .sort((a, b) => root.info(b).at - root.info(a).at || b.id - a.id)
    readonly property int count: root.listed.length
    readonly property int unreadCount: root.listed.filter(n => root.info(n).unread).length
    readonly property var pending: root.all.filter(n => root.info(n).dismissedUntil > 0)

    // Listed notifications by app, newest activity first.
    readonly property var groups: {
        const byApp = Object.create(null);
        const order = [];
        root.listed.forEach(n => {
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
    property var meta: ({})
    property bool open: false
    readonly property string focusedScreen: Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? ""
    property string openScreen: ""

    function info(n) {
        return n ? root.meta[n.id] ?? {} : {};
    }

    function setInfo(n, patch) {
        const meta = Object.assign({}, root.meta);
        meta[n.id] = Object.assign({}, meta[n.id], patch);
        root.meta = meta;
    }

    function isCritical(n) {
        return n?.urgency === NotificationUrgency.Critical;
    }

    function reminderOf(n) {
        return n.hints?.["x-reminder"] ?? "";
    }

    function present(n, restored = null) {
        const now = Date.now();
        const rules = Asset.NotificationRules;
        const choice = Policy.presentation(rules.rule(n.appName || "Notification"), {
            critical: root.isCritical(n),
            reminder: root.reminderOf(n) !== "",
            transient: n.transient,
            open: root.open,
            dnd: rules.dndUntil === -1 || rules.dndUntil > now,
            restored,
            visible: root.toasts.includes(n)
        }, now);
        if (choice.drop) {
            root.dismiss(n);
            return;
        }
        root.setInfo(n, {
            at: restored?.at ?? now,
            snoozed: restored?.snoozed ?? 0,
            dismissedUntil: restored?.dismissedUntil ?? 0,
            unread: choice.unread,
            toastOnly: choice.toastOnly
        });
        if (choice.toast && !restored)
            root.showToast(n);
        else if (!choice.toast && root.toasts.includes(n))
            root.hideToast(n);
        Qt.callLater(root.historyTrim);
    }

    function historyTrim() {
        const expired = Policy.historyExpired(root.listed, root.meta, root.toasts, Asset.NotificationRules.settings, Date.now());
        expired.forEach(n => n.expire());
    }

    // Toast-only notifications have nowhere else to go once their toast is
    // gone, so they are dismissed with it.
    function setToasts(list) {
        const dropped = root.toasts.filter(n => list.indexOf(n) < 0);
        root.toasts = list;
        dropped.filter(n => root.info(n).toastOnly).forEach(n => root.dismiss(n));
        Qt.callLater(root.historyTrim);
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

    function dismissalStart(items) {
        if (!items.length)
            return;
        root.pending.forEach(n => root.dismiss(n));
        const meta = Object.assign({}, root.meta);
        const dismissedUntil = Date.now() + 8000;
        items.forEach(n => meta[n.id] = Object.assign({}, meta[n.id], { dismissedUntil }));
        root.meta = meta;
        root.setToasts(root.toasts.filter(n => !root.info(n).dismissedUntil));
    }

    function undo() {
        root.pending.forEach(n => root.present(n, Object.assign({}, root.info(n), { dismissedUntil: 0 })));
    }

    function snooze(n, until) {
        root.setInfo(n, { snoozed: until, unread: false });
        root.hideToast(n);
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
        const meta = Object.assign({}, root.meta);
        for (const id in meta) {
            if (meta[id].unread)
                meta[id] = Object.assign({}, meta[id], { unread: false });
        }
        root.meta = meta;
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

    // Arrival times and unread marks survive config reloads, like the
    // notifications themselves (keepOnReload). JS objects can't cross the
    // reload into the new engine, so they travel as JSON.
    PersistentProperties {
        id: session

        reloadableId: "notifications"

        property string meta: "{}"

        onReloaded: {
            root.meta = JSON.parse(session.meta);
        }
    }

    onMetaChanged: session.meta = JSON.stringify(root.meta)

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
            if (n.lastGeneration) {
                Qt.callLater(root.restore);
                return;
            }
            const reminder = root.reminderOf(n);
            if (reminder !== "" && !Asset.Reminders.acknowledge(reminder, n.hints?.["x-reminder-token"])) {
                root.dismiss(n);
                return;
            }
            root.present(n);
        }
    }

    function restore() {
        root.all.filter(n => n.lastGeneration).forEach(n => root.present(n, root.info(n)));
    }

    Connections {
        target: server.trackedNotifications

        function onObjectRemovedPost(n) {
            const meta = Object.assign({}, root.meta);
            delete meta[n.id];
            root.meta = meta;
            if (root.toasts.includes(n))
                root.toasts = root.toasts.filter(item => item !== n);
        }
    }

    Connections {
        target: Asset.NotificationRules

        function onRuleChanged(app) {
            root.all.filter(n => (n.appName || "Notification") === app).forEach(n => root.present(n, root.info(n)));
        }

        function onDndChanged() {
            if (Asset.NotificationRules.dnd)
                root.setToasts(root.toasts.filter(n => root.isCritical(n)));
        }

        function onLimitsChanged() {
            root.historyTrim();
        }
    }

    Connections {
        target: Asset.Time

        function onNowChanged() {
            root.historyTrim();
        }
    }

    Timer {
        running: root.pending.length > 0
        interval: Math.max(1, (root.info(root.pending[0]).dismissedUntil ?? 0) - Date.now())
        onTriggered: root.pending.forEach(n => root.dismiss(n))
    }

    Timer {
        interval: 15000
        repeat: true
        running: root.listed.some(n => root.info(n).snoozed > 0)
        onTriggered: {
            const now = Date.now();
            root.listed.filter(n => root.info(n).snoozed > 0 && root.info(n).snoozed <= now).forEach(n => root.present(n));
        }
    }

    IpcHandler {
        target: "center"

        function toggle(): void {
            root.toggleOn(root.focusedScreen);
        }

        function close(): void {
            root.close();
        }

        function clear(): void {
            root.dismissalStart(root.listed);
        }

        // on | off | toggle | 1h | morning
        function dnd(mode: string): void {
            const until = {
                on: -1,
                off: 0,
                toggle: Asset.NotificationRules.dnd ? 0 : -1,
                "1h": Date.now() + 3600000,
                morning: Asset.Time.nextAt(8, 0)
            }[mode];
            if (typeof until === "number")
                Asset.NotificationRules.dndSet(until);
        }

        function remind(text: string): void {
            Asset.Reminders.add(text);
        }
    }
}
