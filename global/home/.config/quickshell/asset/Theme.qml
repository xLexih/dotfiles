pragma Singleton

import Quickshell
import Quickshell.Io
import QtQuick

// Design tokens. Colors come from ~/.config/theme/theme.json, which `theme`
// installs on every switch and rebuild; the file is watched, so everything
// recolors as soon as the theme changes.
Singleton {
    id: root

    readonly property string name: adapter.label
    readonly property var colors: adapter.colors

    // theme.json loads after the first evaluation; without a fallback every
    // color logs "Unable to assign [undefined] to QColor" at startup.
    function pick(key) {
        return root.colors[key] ?? "transparent";
    }

    readonly property color frame: pick("surface")
    readonly property color panel: pick("bgDark")
    readonly property color raised: pick("bg")
    readonly property color input: pick("inputBg")
    readonly property color hover: pick("hoverBg")
    readonly property color border: pick("border")
    readonly property color text: pick("fg")
    readonly property color muted: pick("fgMuted")
    readonly property color accent: pick("accent")
    readonly property color accentBright: pick("accentBright")
    readonly property color accentAlt: pick("accentAlt")
    readonly property color accentText: pick("accentFg")
    readonly property color link: pick("link")
    readonly property color focus: pick("focus")
    readonly property color selection: pick("selectionBg")
    readonly property color selectionText: pick("selectionFg")
    readonly property color danger: pick("red")
    readonly property color warning: pick("yellow")
    readonly property color success: pick("green")
    readonly property color shadow: pick("shadow")
    // No theme has an orange role. The notification dot keeps this color so
    // it reads as "attention" on every theme, light or dark.
    readonly property color attention: "#f59e0b"
    readonly property color attentionBright: "#fbbf24"

    // Frame geometry.
    readonly property int sidebarWidth: 28
    readonly property int outline: 5
    // Frame around floating panels (center, toasts): half the screen frame.
    readonly property int frameWidth: Math.max(2, Math.round(outline / 2))
    readonly property int innerRadius: 14

    // Shape, type and motion.
    readonly property int radius: 10
    readonly property int radiusSmall: 6
    readonly property int gap: 8
    readonly property int fontSmall: 10
    readonly property int fontBody: 11
    readonly property int fontTitle: 12
    readonly property int fontHeading: 13
    readonly property string iconFont: "Material Symbols Rounded"
    readonly property int fast: 120
    readonly property int normal: 200

    function alpha(color, value) {
        return Qt.rgba(color.r, color.g, color.b, value);
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/theme/theme.json"
        watchChanges: true
        onFileChanged: reload()

        JsonAdapter {
            id: adapter

            property string label: ""
            property var colors: ({})
        }
    }
}
