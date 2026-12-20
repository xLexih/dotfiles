import assert from "node:assert/strict";
import test from "node:test";
import { historyExpired, presentation, settingsRead } from "../../global/home/.config/quickshell/asset/NotificationPolicy.mjs";

const now = Date.UTC(2026, 11, 20);
const normal = { mode: "normal", until: 0 };
const event = { critical: false, reminder: false, transient: false, open: false, dnd: false };
const quiet = { toastOnly: false, unread: false, toast: false, drop: false };
const notify = { ...quiet, unread: true, toast: true };
const popup = { ...quiet, toastOnly: true, toast: true };
const drop = { ...quiet, toastOnly: true, drop: true };

test("arrival and snooze expiry respect the open center, app rules and DND", () => {
    for (const critical of [true, false]) {
        const current = { ...event, critical };
        assert.deepEqual(presentation(normal, current, now), notify);
        assert.deepEqual(presentation(normal, { ...current, open: true }, now), quiet);
        assert.deepEqual(presentation(normal, { ...current, dnd: true }, now), { ...notify, toast: critical });
        assert.deepEqual(presentation({ mode: "silent" }, current, now), quiet);
        assert.deepEqual(presentation({ mode: "critical-only" }, current, now), critical ? notify : quiet);
    }
});

test("temporary mute overrides a critical-only rule, then returns to it", () => {
    const rule = { app: "Chat", mode: "critical-only", until: now + 900000 };
    const critical = { ...event, critical: true };
    assert.deepEqual(presentation(rule, critical, rule.until - 1), quiet);
    assert.deepEqual(presentation(rule, critical, rule.until), notify);
    assert.deepEqual(presentation(rule, event, rule.until), quiet);
    assert.deepEqual(settingsRead({ rules: [rule] }, rule.until).rules, [{ ...rule, until: 0 }]);
    assert.deepEqual(settingsRead({ rules: [{ ...rule, mode: "normal" }] }, rule.until).rules, []);
});

test("toast-only notifications never become inaccessible history", () => {
    const never = { mode: "never-retain" };
    assert.deepEqual(presentation(never, event, now), popup);
    assert.deepEqual(presentation(never, { ...event, dnd: true }, now), drop);
    assert.deepEqual(presentation(never, { ...event, restored: {} }, now), drop);
    assert.deepEqual(presentation(normal, { ...event, transient: true, open: true }, now), popup);
    assert.deepEqual(presentation({ mode: "silent" }, { ...event, transient: true }, now), drop);
    assert.deepEqual(presentation({ mode: "silent" }, { ...event, reminder: true, critical: true, open: true, dnd: true }, now), popup);
});

test("restore and undo never replay a toast, and don't resurrect read flags", () => {
    const restored = { ...event, restored: { unread: true } };
    assert.deepEqual(presentation(normal, restored, now), { ...quiet, unread: true });
    assert.deepEqual(presentation(normal, { ...restored, restored: { unread: false } }, now), quiet);
    assert.deepEqual(presentation(normal, { ...restored, open: true }, now), quiet);
    assert.deepEqual(presentation({ mode: "silent" }, restored, now), quiet);
    assert.deepEqual(presentation({ mode: "silent" }, { ...restored, visible: true }, now), quiet);
});

test("count and age expire only inactive history, newest first", () => {
    const listed = [{ id: 1 }, { id: 2 }, { id: 3 }, { id: 4, resident: true }, { id: 5, expireTimeout: 0 }, { id: 6 }, { id: 7 }];
    const meta = {
        1: { at: now }, 2: { at: now - 1 }, 3: { at: now - 2 },
        4: { at: 1 }, 5: { at: 1 }, 6: { at: 1, snoozed: now + 1 }, 7: { at: now - 86400000 }
    };
    const toasts = [listed[0]];
    assert.deepEqual(historyExpired(listed, meta, toasts, { count: 1, days: 1 }, now), [listed[2], listed[6]]);
    assert.deepEqual(historyExpired(listed, meta, toasts, { count: 10, days: 1 }, now), [listed[6]]);
    assert.deepEqual(historyExpired(listed, meta, [], { count: 1, days: 2 }, now), [listed[1], listed[2], listed[6]]);
});

test("settings migrate old mutes and reject invalid history or rules", () => {
    assert.deepEqual(settingsRead({ muted: ["Chat"], dndUntil: -1 }, now), {
        count: 100, days: 7, dndUntil: -1, rules: [{ app: "Chat", mode: "silent", until: 0 }]
    });
    for (const data of [{ count: -1 }, { days: 0 }, { days: "1" }, { dndUntil: 1.5 }, { rules: [{ app: "Chat", mode: "bad" }] }])
        assert.throws(() => settingsRead(data, now));
});
