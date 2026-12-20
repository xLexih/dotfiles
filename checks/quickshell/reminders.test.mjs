import assert from "node:assert/strict";
import test from "node:test";
import {
    acknowledge, alertsPoll, complete, localize, parse, repeatLabel, restore, snooze
} from "../../global/home/.config/quickshell/asset/reminders.mjs";

process.env.TZ = "America/New_York";
const friday = new Date(2026, 2, 6, 10).getTime();
const minute = 60000;

test("checklist text and malformed alarm suffixes are kept intact", () => {
    for (const text of [
        "call mom", "chapter 9", "rent in 3 months", "run in 30 miles", "call in 2h 5mistakes",
        "tea in 2m 30", "run every 0s", "run in 99999999999999 days", "tea at 9:60",
        "pay tomorrow 25:00", "call 13pm", "run daily at 0am", "eat weekdays at 25"
    ])
        assert.deepEqual(parse(text, friday), { text, due: 0 });
});

test("accepts whole duration units, combinations, and existing clock syntax", () => {
    assert.deepEqual(parse("tea in 2Days 1hr15 MINUTES 3 seconds", friday), {
        text: "tea", due: friday + (2 * 86400 + 3600 + 900 + 3) * 1000
    });
    assert.equal(parse("call 5pm", friday).due, new Date(2026, 2, 6, 17).getTime());
    assert.equal(parse("call 12am", friday).due, new Date(2026, 2, 7).getTime());
    assert.equal(parse("eat at 12 pm", friday).due, new Date(2026, 2, 6, 12).getTime());
    assert.equal(parse("eat at 9:30", friday).due, new Date(2026, 2, 7, 9, 30).getTime());
    assert.equal(parse("rent tomorrow 10:00", friday).due, new Date(2026, 2, 7, 10).getTime());
    assert.equal(parse("rent tomorrow", friday).due, new Date(2026, 2, 7, 9).getTime());
});

test("daily reminders keep local time across both DST transitions", () => {
    const spring = parse("water daily at 9", friday);
    const fall = parse("water every day at 9", new Date(2026, 9, 30, 10).getTime());
    for (const [item, hours] of [[spring, 23], [fall, 25]]) {
        assert.equal(item.repeat, "daily");
        const next = complete(item, item.due);
        assert.equal(next.due - item.due, hours * 3600000);
        assert.equal(new Date(next.due).getHours(), 9);
    }
    const skipped = parse("water daily at 2:30", spring.due);
    assert.equal(new Date(skipped.due).getHours(), 3);
    assert.equal(new Date(complete(skipped, skipped.due).due).getHours(), 2);
});

test("weekdays skip weekends and early completion consumes one occurrence", () => {
    const item = parse("standup every weekday at 11", friday);
    const monday = new Date(2026, 2, 9, 11).getTime();
    assert.equal(item.repeat, "weekdays");
    assert.equal(complete(item, friday).due, monday);
    assert.equal(complete(item, monday).due, new Date(2026, 2, 10, 11).getTime());
    assert.equal(parse("standup weekdays", friday).due, new Date(2026, 2, 9, 9).getTime());
});

test("a timezone change moves local clocks but not intervals or snoozes", () => {
    const local = parse("water daily at 11", friday);
    const timer = parse("tea in 60 minutes", friday);
    const later = snooze(local, local.due + 20 * minute);
    process.env.TZ = "America/Chicago";
    try {
        assert.equal(localize(local).due, local.due + 60 * minute);
        assert.equal(localize(timer).due, timer.due);
        assert.equal(localize(later).due, later.due);
        assert.equal(complete(later, later.due).due, new Date(2026, 2, 7, 11).getTime());
    } finally {
        process.env.TZ = "America/New_York";
    }
});

test("missed intervals and repeated snoozes don't shift the original cadence", () => {
    const item = parse("stretch every 1h 30m", friday);
    const later = snooze(snooze(item, friday + 100 * minute), friday + 190 * minute);
    assert.equal(item.due, friday + 90 * minute);
    assert.equal(repeatLabel(item.repeat), "every 1h 30m");
    assert.equal(complete(later, later.due).due, friday + 270 * minute);
    assert.equal(complete(item, friday + 360 * minute).due, friday + 450 * minute);
    assert.equal(complete(item, friday).due, friday + 180 * minute);
});

test("only an acknowledged current delivery stops retries; restart recovers overdue alerts", () => {
    const previous = { id: "tea", text: "tea", due: friday, done: false, fired: true };
    const items = restore([previous, { ...previous, id: "done", done: true }, { ...previous, id: "list", due: 0 }]);
    const deliveries = new Map();
    const sent = [];
    const send = (item, token) => sent.push([item.id, token]);
    assert.equal(alertsPoll(items, deliveries, friday - 1, send), friday);
    assert.deepEqual(sent, []);
    const retry = alertsPoll(items, deliveries, friday, send);
    assert.equal(acknowledge(deliveries, "tea", "stale"), false);
    alertsPoll(items, deliveries, retry - 1, send);
    assert.equal(sent.length, 1);
    alertsPoll(items, deliveries, retry, send);
    assert.equal(acknowledge(deliveries, ...sent[0]), false);
    assert.equal(acknowledge(deliveries, ...sent[1]), true);
    assert.equal(acknowledge(deliveries, ...sent[1]), false);
    assert.equal(alertsPoll(items, deliveries, friday + minute, send), Infinity);
    const saved = JSON.parse(JSON.stringify(items));
    alertsPoll(restore(saved), new Map(), friday + minute, send);
    assert.deepEqual(sent.map(([id]) => id), ["tea", "tea", "tea"]);
    deliveries.delete("tea");
    assert.equal(acknowledge(deliveries, ...sent[1]), false);
});
