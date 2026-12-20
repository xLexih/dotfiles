export const modes = [
    { id: "normal", label: "Normal" },
    { id: "silent", label: "Silent" },
    { id: "critical-only", label: "Critical only" },
    { id: "never-retain", label: "Never retain" }
];

export function settingsRead(data, now = Date.now()) {
    const { count = 100, days = 7, dndUntil = 0, muted = [] } = data;
    if (!Number.isSafeInteger(count) || count < 1 || !Number.isSafeInteger(days) || days < 1)
        throw new Error("Expected positive history limits (count and days)");
    if (!Number.isSafeInteger(dndUntil) || dndUntil < -1)
        throw new Error("Invalid do-not-disturb time");
    if (!Array.isArray(muted))
        throw new Error("Invalid muted app list");
    const entries = data.rules ?? muted.map(app => ({ app, mode: "silent", until: 0 }));
    if (!Array.isArray(entries))
        throw new Error("Invalid notification rules");
    const rules = [];
    for (const entry of entries) {
        if (!entry || typeof entry.app !== "string" || !modes.some(mode => mode.id === entry.mode))
            throw new Error("Invalid app or notification mode");
        const { app, mode, until = 0 } = entry;
        if (!Number.isSafeInteger(until) || until < 0)
            throw new Error("Invalid mute time for " + app);
        if (mode !== "normal" || until > now)
            rules.push({ app: app || "Notification", mode, until: until > now ? until : 0 });
    }
    return { count, days, dndUntil: dndUntil > now || dndUntil === -1 ? dndUntil : 0, rules };
}

export function presentation(rule, event, now) {
    const { critical, reminder, transient, open, dnd, restored } = event;
    const toastOnly = reminder || transient || rule.mode === "never-retain";
    const silent = !reminder && (rule.until > now || rule.mode === "silent" || (rule.mode === "critical-only" && !critical));
    const unread = !toastOnly && !open && !silent && (!restored || !!restored.unread);
    const toast = (!restored || !!event.visible) && !silent && (!dnd || critical) && (!open || toastOnly);
    return { toastOnly, unread, toast, drop: toastOnly && !toast };
}

export function historyExpired(listed, meta, toasts, settings, now) {
    const cutoff = now - settings.days * 86400000;
    let kept = 0;
    return listed.filter(n => {
        const info = meta[n.id];
        if (!info || n.resident || n.expireTimeout === 0 || info.snoozed || toasts.includes(n))
            return false;
        return info.at <= cutoff || ++kept > settings.count;
    });
}
