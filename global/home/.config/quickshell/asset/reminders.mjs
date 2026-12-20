const units = {
    d: 86400000, day: 86400000, days: 86400000,
    h: 3600000, hr: 3600000, hrs: 3600000, hour: 3600000, hours: 3600000,
    m: 60000, min: 60000, mins: 60000, minute: 60000, minutes: 60000,
    s: 1000, sec: 1000, secs: 1000, second: 1000, seconds: 1000
};

function durationParse(text) {
    const part = /(\d+)\s*([a-z]+)\s*/g;
    let end = 0;
    let duration = 0;
    let match;
    while ((match = part.exec(text)) !== null) {
        if (match.index !== end || !Number.isInteger(units[match[2]]))
            return 0;
        duration += Number(match[1]) * units[match[2]];
        end = part.lastIndex;
    }
    return end === text.length ? duration : 0;
}

export function repeatLabel(repeat) {
    if (typeof repeat !== "number")
        return repeat || "";
    const parts = [];
    for (const unit of ["d", "h", "m", "s"]) {
        const count = Math.floor(repeat / units[unit]);
        if (count)
            parts.push(count + unit);
        repeat %= units[unit];
    }
    return "every " + parts.join(" ");
}

function localTime(local) {
    return new Date(local.year, local.month, local.day, local.hour, local.minute).getTime();
}

function localNext(after, hour, minute, weekdays, tomorrow) {
    const date = new Date(after);
    if (tomorrow)
        date.setDate(date.getDate() + 1);
    while (Number.isFinite(date.getTime())) {
        const local = { year: date.getFullYear(), month: date.getMonth(), day: date.getDate(), hour, minute };
        const due = localTime(local);
        if (due > after && (!weekdays || (date.getDay() !== 0 && date.getDay() !== 6)))
            return { local, due };
        date.setDate(date.getDate() + 1);
    }
    throw new RangeError("No valid local reminder date");
}

export function parse(input, now) {
    const text = input.trim();
    const plain = { text, due: 0 };
    const relative = text.match(/^(.+?)\s+(in|every)\s+(\d[\da-z\s]*)$/i);
    if (relative) {
        const duration = durationParse(relative[3].toLowerCase());
        const due = now + duration;
        if (!duration || !Number.isFinite(new Date(due).getTime()))
            return plain;
        const result = { text: relative[1], due };
        if (relative[2].toLowerCase() === "every")
            result.repeat = duration;
        return result;
    }

    const clock = text.match(/^(.+?)\s+(at\s+)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/i);
    const prefix = clock ? clock[1] : text;
    const period = prefix.match(/^(.+?)\s+(tomorrow|daily|weekdays?|every\s+(day|weekday))$/i);
    if (!period && !(clock && (clock[2] || clock[4] || clock[5])))
        return plain;
    let hour = clock ? Number(clock[3]) : 9;
    const minute = clock && clock[4] ? Number(clock[4]) : 0;
    if (clock && clock[5]) {
        if (hour < 1 || hour > 12)
            return plain;
        hour = hour % 12 + (clock[5].toLowerCase() === "pm" ? 12 : 0);
    }
    if (hour > 23 || minute > 59)
        return plain;
    const tomorrow = period && period[2].toLowerCase() === "tomorrow";
    const weekdays = period && /weekday/i.test(period[2]);
    const result = localNext(now, hour, minute, weekdays, tomorrow);
    result.text = period ? period[1] : prefix;
    if (period && !tomorrow)
        result.repeat = weekdays ? "weekdays" : "daily";
    return result;
}

function validTime(value) {
    return Number.isSafeInteger(value) && value >= 0 && Number.isFinite(new Date(value).getTime());
}

function validLocal(local) {
    return local && Number.isInteger(local.year) && Number.isInteger(local.month) && Number.isInteger(local.day)
        && Number.isInteger(local.hour) && local.hour >= 0 && local.hour < 24
        && Number.isInteger(local.minute) && local.minute >= 0 && local.minute < 60
        && validTime(localTime(local));
}

export function restore(items) {
    if (!Array.isArray(items))
        return [];
    const restored = [];
    const ids = new Set();
    for (const item of items) {
        if (!item || typeof item.text !== "string" || !item.text || typeof item.id !== "string" || !item.id
                || ids.has(item.id) || !validTime(item.due) || (item.snoozedFrom !== undefined && !validTime(item.snoozedFrom))
                || (item.local !== undefined && !validLocal(item.local))
                || (item.repeat !== undefined && !(item.due && (validTime(item.repeat) && item.repeat > 0
                    || ((item.repeat === "daily" || item.repeat === "weekdays") && item.local))))) {
            console.warn("Invalid saved reminder at index", items.indexOf(item));
            continue;
        }
        ids.add(item.id);
        delete item.fired;
        restored.push(item);
    }
    return restored;
}

export function localize(item) {
    if (!item.local || item.done || item.snoozedFrom)
        return item;
    const due = localTime(item.local);
    return due === item.due ? item : Object.assign({}, item, { due });
}

export function snooze(item, until) {
    return Object.assign({}, item, { due: until, done: false, snoozedFrom: item.snoozedFrom || item.due });
}

export function complete(item, now) {
    if (!item.repeat)
        return Object.assign({}, item, { done: true });
    const next = { id: item.id, text: item.text, repeat: item.repeat, done: false };
    if (typeof item.repeat === "number") {
        const anchor = item.snoozedFrom || item.due;
        const slots = Math.max(1, Math.floor((now - anchor) / item.repeat) + 1);
        next.due = anchor + slots * item.repeat;
        return next;
    }
    const after = Math.max(now, localTime(item.local));
    return Object.assign(next, localNext(after, item.local.hour, item.local.minute, item.repeat === "weekdays", false));
}

export function alertsPoll(items, deliveries, now, send) {
    let next = Infinity;
    for (const item of items) {
        if (item.done || !item.due)
            continue;
        const pending = deliveries.get(item.id);
        if (pending && pending.acknowledged)
            continue;
        let at = pending ? pending.retry : item.due;
        if (at <= now) {
            const token = now.toString(36) + Math.random().toString(36).slice(2);
            at = now + 15000;
            deliveries.set(item.id, { token, retry: at });
            send(item, token);
        }
        next = Math.min(next, at);
    }
    return next;
}

export function acknowledge(deliveries, id, token) {
    const pending = deliveries.get(id);
    if (!pending || pending.acknowledged || pending.token !== token)
        return false;
    pending.acknowledged = true;
    return true;
}
