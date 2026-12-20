# Desktop

Quickshell draws a frame around the Hyprland desktop. The bar runs down
the left edge. Two dots on the right open the notification center and notes.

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

## Notification center

Click the top-right dot or press `SUPER + B` to open the center. The dot
pulses orange for unread notifications and due reminders.

The center shows the current media and three sections. Click a section
title to collapse or expand it:

- Reminders: a checklist with optional alarms and repeating tasks.
- Notifications: messages grouped by app. Click a notification to open its
  sender if the app provides an action. Hover to snooze or dismiss it.
- Projects: directories registered with [`project-cleanup`](project-cleanup.md).
  Click a project to open a terminal there. Hover to postpone or pause cleanup,
  run it now or forget the project.

## Notifications

Popups appear in the top-right corner for 3 seconds. Hover to pause the
countdown bar. Critical and resident popups stay until hidden. Click the
popup to hide it without clearing its history. Click **×** to dismiss it.
**Undo** restores the last dismissal, including a whole app or **Clear all**,
for 8 seconds, unless the sender has already closed it.

The bell in the center header sets **Do not disturb** for 1 hour, until
08:00 or until switched off. Critical popups still get through. Snoozed
notifications follow the same rules as new arrivals. If the center already
shows the notification, it gets no unread mark or second popup.

Use the bell beside an app name to pick a rule:

| Rule | Popup and unread dot | History |
| --- | --- | --- |
| Normal | Yes | Yes |
| Silent | No | Yes |
| Critical only | Only for critical notifications | Yes |
| Never retain | Popup only, no unread dot | No; removes this app's history |

Mute an app for **15m**, **1h** or until **Tomorrow** at 09:00 local time.
The previous rule resumes afterward. Apps with a rule stay listed even
without history. Choose **Normal** to reset a rule and end a mute.

Click the history icon beside **Notifications** to change the count and
age limits. By default, the center keeps the latest 100 items for up to
7 days. Visible popups, snoozed items, resident notifications and those
the sender marked never to expire don't count toward either limit.
Transient popups and reminder alarms never enter history.

## Reminders

End a checklist item with a time to set an alarm: `stretch in 20m`,
`standup at 9:30`, `call 5pm` or `pay rent tomorrow 10:00`. Invalid times
or units stay in the checklist as text. For repeating alarms, try:

- `water daily at 8:30` or `standup weekdays at 9` for local clock times.
  `every day` and `every weekday` also work. The default time is 09:00.
- `stretch every 1h 30m` for a fixed interval.

**Done** advances a repeating reminder to its next future time. Missed
alarms produce one alert, not a backlog. **Later** snoozes this occurrence
for 10 minutes. Overdue reminders alert again after a restart. **Undo**
restores a removed reminder or the last **Remove done** for 8 seconds.

Settings, reminders and notes live in `~/.local/state/quickshell/` or
`$XDG_STATE_HOME/quickshell/`. Notification content stays in memory.
Run `qs ipc show` to list commands or `qs ipc call center remind 'tea in 5m'`
to add a reminder.

## Keyboard shortcuts

Keys beyond the usual window management (`global/home/.config/hypr/hyprland.lua`
and `users/lex/home/.config/hypr/hyprland.lua`):

| Keys | Action |
| --- | --- |
| volume, mute, mic mute, brightness keys | change the value and show the swayosd popup |
| `SUPER + N` | night light on/off; it also follows the schedule in `global/home/.config/hypr/hyprsunset.conf` (4500 K from 21:00 to 07:00) |
| `SUPER + B` | open or close the center |
| `SUPER + SHIFT + B` | do not disturb on/off |
| `SUPER + CTRL + B` | start Quickshell if it isn't running |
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

<div align="right">

Updated by GPT-6.3 Astra

</div>
