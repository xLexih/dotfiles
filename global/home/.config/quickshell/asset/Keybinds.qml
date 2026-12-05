pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Hyprland's binds, read from `hyprctl binds -j` each time the sheet opens,
// so it always shows the running config. hyprland.lua describes every bind
// as "Section: what it does [keys as written]"; binds without a description
// fall back to hyprctl's dispatcher and keys. Binds with the same text and
// modifiers merge into one row ("Super + 0–9 / Numpad").
Singleton {
    id: root

    property bool open: false
    property string query: ""
    // [{ section, rows: [{ text, combos: [{ mods: [string], keys: [string] }] }] }]
    property var sections: []

    readonly property var filtered: {
        const query = root.query.trim().toLowerCase();
        if (query === "")
            return root.sections;
        return root.sections.map(section => ({
                    section: section.section,
                    rows: section.rows.filter(row => (section.section + " " + row.text + " " + row.combos.map(root.comboText).join(" ")).toLowerCase().includes(query))
                })).filter(section => section.rows.length > 0);
    }

    readonly property var modBits: [[64, "SUPER"], [4, "CTRL"], [8, "ALT"], [1, "SHIFT"]]
    readonly property var keyNames: ({
            SUPER: "Super",
            CTRL: "Ctrl",
            ALT: "Alt",
            SHIFT: "Shift",
            "code:248": "Fn",
            "code:107": "Print",
            left: "←",
            right: "→",
            up: "↑",
            down: "↓",
            slash: "/",
            "mouse:272": "Left drag",
            "mouse:273": "Right drag",
            mouse_up: "Wheel up",
            mouse_down: "Wheel down",
            "switch:on:Lid Switch": "Close lid",
            "switch:off:Lid Switch": "Open lid",
            XF86AudioRaiseVolume: "Volume +",
            XF86AudioLowerVolume: "Volume −",
            XF86AudioMute: "Mute",
            XF86AudioMicMute: "Mic mute",
            XF86MonBrightnessUp: "Brightness +",
            XF86MonBrightnessDown: "Brightness −",
            XF86AudioNext: "Next",
            XF86AudioPrev: "Previous",
            XF86AudioPlay: "Play",
            XF86AudioPause: "Pause"
        })

    function toggle() {
        root.open ? root.close() : root.show();
    }

    function show() {
        root.query = "";
        root.open = true;
        if (!fetch.running)
            fetch.running = true;
    }

    function close() {
        root.open = false;
    }

    function keyName(key) {
        if (key.startsWith("KP_"))
            return "Numpad";
        return root.keyNames[key] ?? (key.length === 1 ? key.toUpperCase() : key.replace(/^XF86/, ""));
    }

    // "SUPER + SHIFT + slash" → { mods: ["Super"], key: "?" }.
    function splitKeys(text) {
        const tokens = text.split("+").map(token => token.trim()).filter(token => token !== "");
        let key = tokens.pop() ?? "";
        let mods = tokens;
        if (key === "slash" && mods.includes("SHIFT")) {
            key = "?";
            mods = mods.filter(mod => mod !== "SHIFT");
        }
        return { mods: mods.map(root.keyName), key: root.keyName(key) };
    }

    // Digit runs read as a range; the four arrows as one name.
    function compactKeys(keys) {
        const digits = keys.filter(key => /^\d$/.test(key));
        let rest = keys.filter(key => !/^\d$/.test(key));
        if (["←", "→", "↑", "↓"].every(key => rest.includes(key)))
            rest = ["Arrows"].concat(rest.filter(key => !["←", "→", "↑", "↓"].includes(key)));
        return (digits.length > 2 ? ["0–9"] : digits).concat(rest);
    }

    function comboText(combo) {
        return combo.mods.concat([combo.keys.join(" / ")]).join(" + ");
    }

    function parse(text) {
        const sections = [];
        const bySection = {};
        JSON.parse(text).forEach(bind => {
            const match = (bind.description ?? "").match(/^(?:([^:]+):\s*)?(.*?)\s*(?:\[([^\]]+)\])?$/);
            const name = match[1] ?? "Other";
            const label = match[2] || bind.dispatcher;
            const fallback = root.modBits.filter(([bit]) => bind.modmask & bit).map(([, mod]) => mod).concat([bind.key !== "" ? bind.key : "code:" + bind.keycode]).join(" + ");
            const { mods, key } = root.splitKeys(match[3] ?? fallback);
            if (!bySection[name]) {
                bySection[name] = { section: name, rows: [] };
                sections.push(bySection[name]);
            }
            const rows = bySection[name].rows;
            let row = rows.find(entry => entry.text === label);
            if (!row) {
                row = { text: label, combos: [] };
                rows.push(row);
            }
            const combo = row.combos.find(entry => entry.mods.join() === mods.join());
            if (!combo)
                row.combos.push({ mods, keys: [key] });
            else if (!combo.keys.includes(key))
                combo.keys.push(key);
        });
        sections.forEach(section => section.rows.forEach(row => row.combos.forEach(combo => combo.keys = root.compactKeys(combo.keys))));
        return sections;
    }

    Process {
        id: fetch

        command: ["hyprctl", "binds", "-j"]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.sections = root.parse(this.text);
                } catch (error) {
                    console.warn("keybinds: cannot read hyprctl binds:", error);
                }
            }
        }
    }

    IpcHandler {
        target: "keybinds"

        function toggle(): void {
            root.toggle();
        }

        function close(): void {
            root.close();
        }
    }
}
