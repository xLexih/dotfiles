local terminal = "kitty"
local fileManager = "nautilus"
local menu = "rofi -show drun"
local mainMod = "SUPER"

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = 1 })

hl.env("XDG_SESSION_TYPE", "wayland")

-- Hyprland itself imports the session variables and starts
-- hyprland-session.target, but not before this hook runs: `theme reload`
-- asked for the portal while graphical-session.target was still inactive,
-- and the portal's start failed. Importing and starting here as well is a
-- no-op for Hyprland's own call and makes the reload wait for the target.
hl.on("hyprland.start", function()
    hl.exec_cmd("dbus-update-activation-environment --systemd DISPLAY WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP XDG_SESSION_DESKTOP XDG_SESSION_TYPE && systemctl --user start hyprland-session.target && theme reload")
end)
-- Stop session services (bar helpers, portals) while the compositor still
-- runs, so they exit cleanly instead of crashing and restarting without it.
-- os.execute waits; hl.exec_cmd would return before they're stopped.
hl.on("hyprland.shutdown", function()
    os.execute("systemctl --user stop graphical-session.target; systemctl --user unset-environment WAYLAND_DISPLAY DISPLAY HYPRLAND_INSTANCE_SIGNATURE")
end)

hl.config({
    general = {
        gaps_in = 3,
        gaps_out = 3,
        border_size = 2,
        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },
    decoration = {
        rounding = 10,
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        shadow = { enabled = true, range = 4, render_power = 3 },
        blur = { enabled = true, size = 3, passes = 1, vibrancy = 0.1696 },
    },
    animations = { enabled = true },
    dwindle = {
        force_split = 0,
        preserve_split = true,
        smart_split = false,
        smart_resizing = true,
        permanent_direction_override = false,
        split_width_multiplier = 1.0,
        use_active_for_splits = true,
        default_split_ratio = 1.0,
    },
    misc = {
        vrr = 2,
        on_focus_under_fullscreen = 1,
        focus_on_activate = true,
        force_default_wallpaper = -1,
    },
    -- Fullscreen games skip compositing: one frame less latency.
    render = { direct_scanout = 2 },
    input = {
        kb_layout = "us",
        kb_variant = "",
        kb_model = "",
        kb_options = "",
        kb_rules = "",
        follow_mouse = 1,
        sensitivity = 0,
        numlock_by_default = true,
        touchpad = { disable_while_typing = false, natural_scroll = false },
    },
    gestures = {
        workspace_swipe_distance = 400,
        workspace_swipe_min_speed_to_force = 30,
        workspace_swipe_cancel_ratio = 0.5,
        workspace_swipe_forever = true,
    },
    xwayland = { use_nearest_neighbor = true, force_zero_scaling = true },
})

function powerSaverSet(enabled)
    hl.config({
        decoration = { blur = { enabled = not enabled }, shadow = { enabled = not enabled } },
        animations = { enabled = not enabled },
    })
    local choose = enabled and math.min or math.max
    for _, panel in ipairs(hl.get_monitors()) do
        if panel.name:match("^eDP") then
            local rate
            for _, mode in ipairs(panel.available_modes) do
                if mode.width == panel.width and mode.height == panel.height then
                    rate = rate and choose(rate, mode.refresh_rate) or mode.refresh_rate
                end
            end
            if rate then
                hl.monitor({ output = panel.name, mode = ("%dx%d@%.3f"):format(panel.width, panel.height, rate) })
            end
        end
    end
end

hl.on("config.reloaded", function()
    if #hl.get_monitors() == 0 then return end
    hl.exec_cmd("systemctl --user try-reload-or-restart power-profile-session.service")
end)

local curves = {
    { "easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } } },
    { "easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } } },
    { "linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } } },
    { "almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } } },
    { "quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } } },
}
for _, curve in ipairs(curves) do hl.curve(curve[1], curve[2]) end

local animations = {
    { leaf = "global", enabled = true, speed = 10, bezier = "default" },
    { leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" },
    { leaf = "windows", enabled = true, speed = 4.79, bezier = "easeOutQuint" },
    { leaf = "windowsIn", enabled = true, speed = 4.1, bezier = "easeOutQuint", style = "popin 87%" },
    { leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "linear", style = "popin 87%" },
    { leaf = "fadeIn", enabled = true, speed = 1.73, bezier = "almostLinear" },
    { leaf = "fadeOut", enabled = true, speed = 1.46, bezier = "almostLinear" },
    { leaf = "fade", enabled = true, speed = 3.03, bezier = "quick" },
    { leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" },
    { leaf = "layersIn", enabled = true, speed = 4, bezier = "easeOutQuint", style = "fade" },
    { leaf = "layersOut", enabled = true, speed = 1.5, bezier = "linear", style = "fade" },
    { leaf = "fadeLayersIn", enabled = true, speed = 1.79, bezier = "almostLinear" },
    { leaf = "fadeLayersOut", enabled = true, speed = 1.39, bezier = "almostLinear" },
    { leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" },
    { leaf = "workspacesIn", enabled = true, speed = 1.21, bezier = "almostLinear", style = "fade" },
    { leaf = "workspacesOut", enabled = true, speed = 1.94, bezier = "almostLinear", style = "fade" },
}
for _, animation in ipairs(animations) do hl.animation(animation) end

hl.window_rule({ name = "kitty-scroll", match = { class = "(kitty)" }, scroll_touchpad = 1.5 })
hl.window_rule({ name = "suppress-maximize", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
    name = "fix-xwayland-drags",
    match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
    no_focus = true,
})
hl.window_rule({ name = "intellij-main", match = { class = "^(jetbrains-idea)$", title = "negative:^(win.*)?$" }, float = false })
hl.window_rule({
    name = "intellij-popups",
    match = { class = "^(jetbrains-idea)$", title = "^win.*$" },
    no_focus = true,
    no_initial_focus = true,
    float = true,
    no_blur = true,
    no_shadow = true,
})
-- Untitled floating dialogs (Search Everywhere, Find) lose focus to the editor otherwise.
hl.window_rule({ name = "intellij-stayfocused", match = { class = "^(jetbrains-idea)$", title = "^$", float = true }, stay_focused = true })
hl.window_rule({ name = "jetbrains-all", match = { class = "(jetbrains-.*)" }, no_anim = true, no_initial_focus = true })
hl.window_rule({ name = "quickshell-notes", match = { title = "^Notes$" }, float = true, size = { 320, 400 }, center = true })
hl.window_rule({ name = "quickshell-nmtui", match = { class = "^nmtui$" }, float = true, size = { 760, 560 }, center = true })
-- Replaces the removed dwindle.special_scale_factor = 0.933333 (about 3.3% margin per side on 1920x1200).
hl.workspace_rule({ workspace = "s[true]", gaps_out = { top = 42, right = 66, bottom = 42, left = 66 } })

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

-- Binds describe themselves for the keybind sheet (Fn + ?), which reads
-- `hyprctl binds`. Hyprland only reports a dispatcher's name there, so every
-- hl.dsp call is recorded, and hl.bind turns the record into the bind's
-- description: "Section: what it does [keys as written]". A bind can still
-- pass its own { description = "Section: text" }. Media keys get the host's
-- prefix (dotfiles.vars."hypr.mediaKeys"): on the laptop they sit behind Fn.
local mediaKeys = "{{hypr.mediaKeys}}"
local dispatches = setmetatable({}, { __mode = "k" })
local function record(namespace, prefix)
    for name, value in pairs(namespace) do
        if type(value) == "table" then
            record(value, prefix .. name .. ".")
        elseif type(value) == "function" then
            namespace[name] = function(...)
                local dispatcher = value(...)
                dispatches[dispatcher] = { name = prefix .. name, arg = (...) }
                return dispatcher
            end
        end
    end
end
record(hl.dsp, "")

local windowActions = { close = "Close", float = "Float", center = "Center", fullscreen = "Fullscreen", pseudo = "Pseudotile", cycle_next = "Cycle focus", drag = "Drag to move", pin = "Pin", kill = "Kill" }

-- Section and text for a dispatch. Numbered workspaces share one text, so
-- the sheet shows them as one row.
local function describe(keys, dispatch)
    local name, arg = dispatch.name, dispatch.arg
    if keys:find("XF86") then
        local key = keys:match("XF86(%w+)"):gsub("^Audio", ""):gsub("^Mon", ""):gsub("(%l)(%u)", "%1 %2")
        return "Media", key:sub(1, 1) .. key:sub(2):lower()
    end
    if name == "exec_cmd" then return "Commands", arg end
    if name == "focus" or name == "window.move" then
        local workspace = type(arg) == "table" and arg.workspace
        if not workspace then return "Windows", name == "focus" and "Focus" or "Move" end
        local verb = name == "focus" and "Go to" or "Move window to"
        if workspace == "e+1" then return "Workspaces", verb .. " next" end
        if workspace == "e-1" then return "Workspaces", verb .. " previous" end
        if tostring(workspace):find("^special") then return "Workspaces", verb .. " special workspace" end
        return "Workspaces", verb
    end
    if name == "window.resize" then return "Windows", arg and "Resize" or "Drag to resize" end
    if name == "workspace.toggle_special" then return "Workspaces", "Special workspace" end
    if name == "layout" then return "Windows", "Layout " .. tostring(arg) end
    if name == "dpms" then return "System", "Screen " .. tostring(type(arg) == "table" and arg.action or "toggle") end
    if name == "exit" then return "System", "Exit Hyprland" end
    local namespace, action = name:match("^(%w+)%.(.+)$")
    action = action or name
    local section = namespace == "window" and "Windows" or namespace == "workspace" and "Workspaces" or "Other"
    return section, windowActions[action] or (action:gsub("_", " "))
end

local rawBind = hl.bind
hl.bind = function(keys, dispatcher, flags)
    flags = flags or {}
    local dispatch = dispatches[dispatcher]
    if not flags.description and dispatch then
        local section, text = describe(keys, dispatch)
        flags.description = section .. ": " .. text
    end
    if flags.description then
        local shown = keys:find("^XF86") and mediaKeys .. keys or keys
        flags.description = flags.description .. " [" .. shown .. "]"
    end
    return rawBind(keys, dispatcher, flags)
end

local function bind(keys, dispatcher, flags) hl.bind(mainMod .. " + " .. keys, dispatcher, flags) end
bind("Q", hl.dsp.exec_cmd(terminal))
bind("C", hl.dsp.window.close())
bind("M", hl.dsp.exit())
bind("E", hl.dsp.exec_cmd(fileManager))
bind("V", hl.dsp.window.float())
bind("R", hl.dsp.exec_cmd(menu))
bind("P", hl.dsp.window.pseudo())
bind("D", hl.dsp.layout("togglesplit"))

for _, direction in ipairs({ "left", "right", "up", "down" }) do
    bind(direction, hl.dsp.focus({ direction = direction }))
    bind("SHIFT + " .. direction, hl.dsp.window.move({ direction = direction }))
end
bind("Tab", hl.dsp.window.cycle_next())
hl.bind("CTRL + ALT + left", hl.dsp.focus({ workspace = "e-1" }))
hl.bind("CTRL + ALT + right", hl.dsp.focus({ workspace = "e+1" }))
hl.bind("CTRL + ALT + SHIFT + left", hl.dsp.window.move({ workspace = "e-1" }))
hl.bind("CTRL + ALT + SHIFT + right", hl.dsp.window.move({ workspace = "e+1" }))
bind("S", hl.dsp.workspace.toggle_special("magic"))
bind("SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

local keypad = { "KP_End", "KP_Down", "KP_Next", "KP_Left", "KP_Begin", "KP_Right", "KP_Home", "KP_Up", "KP_Prior", "KP_Insert" }
for workspace = 1, 10 do
    local key = workspace % 10
    bind(tostring(key), hl.dsp.focus({ workspace = workspace }))
    bind("SHIFT + " .. key, hl.dsp.window.move({ workspace = workspace }))
    bind(keypad[workspace], hl.dsp.focus({ workspace = workspace }))
    bind("SHIFT + " .. keypad[workspace], hl.dsp.window.move({ workspace = workspace }))
end

bind("ALT + right", hl.dsp.window.resize({ x = 50, y = 0, relative = true }))
bind("ALT + left", hl.dsp.window.resize({ x = -50, y = 0, relative = true }))
bind("ALT + up", hl.dsp.window.resize({ x = 0, y = -50, relative = true }))
bind("ALT + down", hl.dsp.window.resize({ x = 0, y = 50, relative = true }))
bind("mouse_down", hl.dsp.focus({ workspace = "e+1" }))
bind("mouse_up", hl.dsp.focus({ workspace = "e-1" }))
bind("mouse:272", hl.dsp.window.drag(), { mouse = true })
bind("mouse:273", hl.dsp.window.resize(), { mouse = true })

-- swayosd-client changes the value and shows the on-screen display.
local mediaBinds = {
    { "XF86AudioRaiseVolume", "swayosd-client --output-volume +5", { locked = true, repeating = true } },
    { "XF86AudioLowerVolume", "swayosd-client --output-volume -5", { locked = true, repeating = true } },
    { "XF86AudioMute", "swayosd-client --output-volume mute-toggle", { locked = true } },
    { "XF86AudioMicMute", "swayosd-client --input-volume mute-toggle", { locked = true } },
    { "XF86MonBrightnessUp", "swayosd-client --brightness +10", { locked = true, repeating = true } },
    { "XF86MonBrightnessDown", "swayosd-client --brightness -10", { locked = true, repeating = true } },
    { "XF86AudioNext", "playerctl next", { locked = true } },
    { "XF86AudioPause", "playerctl play-pause", { locked = true } },
    { "XF86AudioPlay", "playerctl play-pause", { locked = true } },
    { "XF86AudioPrev", "playerctl previous", { locked = true } },
}
for _, mediaBind in ipairs(mediaBinds) do hl.bind(mediaBind[1], hl.dsp.exec_cmd(mediaBind[2]), mediaBind[3]) end

bind("N", hl.dsp.exec_cmd("night-light"))
bind("B", hl.dsp.exec_cmd("qs ipc call center toggle"))
bind("SHIFT + B", hl.dsp.exec_cmd("qs ipc call center dnd toggle"))
bind("CTRL + B", hl.dsp.exec_cmd("qs --no-duplicate"), { description = "System: Start Quickshell if stopped" })
-- Keybind sheet: Fn + ? on the laptop (its Fn sends keycode 248, see
-- hosts/laptop/power.nix), Super + ? on keyboards without that Fn.
hl.bind("SHIFT + code:248 + slash", hl.dsp.exec_cmd("qs ipc call keybinds toggle"))
bind("SHIFT + slash", hl.dsp.exec_cmd("qs ipc call keybinds toggle"))

bind("F", hl.dsp.window.fullscreen())
bind("Space", hl.dsp.window.float())
bind("Space", hl.dsp.window.center())

-- Border colors and cursor of the current theme, written by `theme`.
pcall(dofile, os.getenv("HOME") .. "/.config/hypr/theme.lua")
