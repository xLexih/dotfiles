# Desktop

Hyprland with a Quickshell frame around the screen. The left side of the
frame is the bar, top to bottom:

| Item | Hover | Click | Scroll |
| --- | --- | --- | --- |
| Clock | date | | |
| Workspace pills (this monitor) | | switch | step through |
| Brightness (laptops) | percentage | | 5% steps |
| Volume | output and level | left: mute, right: pwvucontrol | 5% steps, up to 150% |
| Network | connection | left: nmtui, right: Wi-Fi on/off | |
| Battery (laptops), power profile icon (desktop) | level, time left, power profile | cycle power profile | |
| Gear (bottom) | current theme | left: next theme, right: previous | |
| Dot in the top-right corner | unread count, due reminders | center | |
| Dot in the bottom-right corner | | notes popup | |

The top-right dot pulses orange while notifications are unread or a reminder
is due.

Notifications pop up in the top-right corner for 3 s. The bar under a popup
shows the time left and stops while the pointer is on it. A click hides the
popup; the notification stays in the center. Critical notifications stay
until hidden.

The center shows the playing media and three sections; click a section
title to fold it:

- Reminders: a checklist. A time at the end of the text sets an alarm:
  `stretch in 20m`, `standup at 9:30`, `call 5pm`, `pay rent tomorrow 10:00`.
  The alarm is a notification with Done and Later.
- Notifications, grouped by app. Hover one to snooze it (it comes back
  unread), mute its app (no popups, no unread dot) or dismiss it. Click it
  to open the sender.
- Projects registered with [`project-cleanup`](project-cleanup.md). Click
  one for a terminal in its directory; hover it to postpone, pause, clean
  now or forget it.

The bell in the center's header sets do not disturb: 1 hour, until 8:00 or
on. Critical notifications still pop up. Muted apps and the do-not-disturb
state are saved in `~/.local/state/quickshell/`, with the reminders and the
note. `qs ipc show` lists the IPC calls (`qs ipc call center remind 'tea in
5m'`).

Keys beyond the usual window management (`global/home/.config/hypr/hyprland.lua`
and `users/lex/home/.config/hypr/hyprland.lua`):

| Keys | Action |
| --- | --- |
| volume, mute, mic mute, brightness keys | change the value and show the swayosd popup |
| `SUPER + N` | night light on/off; it also follows the schedule in `global/home/.config/hypr/hyprsunset.conf` (4500 K from 21:00 to 07:00) |
| `SUPER + B` | open or close the center |
| `SUPER + SHIFT + B` | do not disturb on/off |
| `Fn + ?` (laptop), `SUPER + ?` | keybind sheet; type to filter, Escape closes |
| `SUPER + Print` | region screenshot to the clipboard |
| `SUPER + SHIFT + Print` | region screenshot into flameshot for annotation |

The keybind sheet reads the running binds from `hyprctl binds`, so it shows
every bind of every layer without upkeep. `hyprland.lua` wraps `hl.bind`
and describes each bind from its dispatcher: window actions go under
Windows, workspace moves under Workspaces, `XF86` keys under Media, commands
under Commands with the command as text. Pass `{ description = "Section:
text" }` to override one. `dotfiles.vars."hypr.mediaKeys"` prefixes the
media keys (`"Fn + "` on the laptop).
