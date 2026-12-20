pragma Singleton

import Quickshell
import QtQuick

// One minute-precision clock for every relative label, and the formatters
// that turn timestamps (ms since epoch) into short text.
Singleton {
    id: root

    readonly property real now: systemClock.date.getTime()

    // 45s, 40m, 3h 12m, 2d 5h.
    function duration(ms) {
        const minutes = Math.floor(Math.max(0, ms) / 60000);
        if (minutes < 1)
            return "<1m";
        if (minutes < 60)
            return minutes + "m";
        const hours = Math.floor(minutes / 60);
        if (hours < 24)
            return hours + "h" + (minutes % 60 ? " " + minutes % 60 + "m" : "");
        return Math.floor(hours / 24) + "d" + (hours % 24 ? " " + hours % 24 + "h" : "");
    }

    // "now", "5m", "3h", "2d": how long ago `at` was.
    function age(at) {
        const ms = root.now - at;
        return ms < 60000 ? "now" : root.duration(ms).split(" ")[0];
    }

    // "14:30" today, "tomorrow 9:00", "Mon 9:00" within a week, else a date.
    function clock(at) {
        const date = new Date(at);
        const today = new Date(root.now);
        const day = d => Date.UTC(d.getFullYear(), d.getMonth(), d.getDate());
        const days = (day(date) - day(today)) / 86400000;
        const time = Qt.formatTime(date, "H:mm");
        if (days === 0)
            return time;
        if (days === 1)
            return "tomorrow " + time;
        if (days > 1 && days < 7)
            return Qt.formatDate(date, "ddd") + " " + time;
        return Qt.formatDate(date, "d MMM") + " " + time;
    }

    // The next hour:minute from now (today or tomorrow), in ms since epoch.
    function nextAt(hour, minute, tomorrow = false) {
        const date = new Date();
        date.setHours(hour, minute, 0, 0);
        if (tomorrow || date.getTime() <= Date.now())
            date.setDate(date.getDate() + 1);
        return date.getTime();
    }

    SystemClock {
        id: systemClock
        precision: SystemClock.Minutes
    }
}
