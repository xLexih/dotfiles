# Project cleanup

Use `cleanup_on_idle` to stop containers or remove build output after you
leave a project. Add it after `use flake` in the project's `.envrc`:

```bash
use flake
cleanup_on_idle 1h 'project-cleanup docker-stop; cargo clean'
```

Run `direnv allow` and enter the project. The delay accepts `s`, `m`, `h` and
`d`, also combined (`1h30m`). Only projects that call `cleanup_on_idle` register.

A project is in use while any of your processes has its working directory
inside it: shells, editors started there, agents, builds. The [systemd user
timer](../modules/services/project-cleanup.nix) checks `/proc` five minutes
after startup and five minutes after each scan finishes. A scan records
activity and runs each due cleanup once. Automatic runs send a notification.

The [direnv hook](../global/home/.config/direnv/direnvrc) registers a path and
delay, not a command. Each cleanup loads the project's allowed `.envrc` through
[`direnv exec`](https://direnv.net/man/direnv.1.html) and runs its current
command in that directory with the dev shell's tools. Removing the hook call
and allowing the edited file unregisters it on the next cleanup. A blocked
file, an execution error (including exit 64), or a 15-minute timeout counts as
a failure. A failed or completed cleanup won't run automatically again until
new activity, `resume` or `postpone` restarts the countdown.

## Commands

`DIR` defaults to the current directory. A subdirectory selects the innermost
registered project. If the directory no longer exists, use its exact registered
path; a missing child never selects its parent.

| Command | Action |
| --- | --- |
| `project-cleanup status [--json]` | projects, their last activity and cleanup state; `--json` feeds the notification center |
| `project-cleanup explain [DIR]` | show the decision, delay, last outcome and active process IDs, names and working directories |
| `project-cleanup scan --dry-run` | preview which projects a scan would clean, mark active, skip or forget, without writing state |
| `project-cleanup logs [DIR]` | print the latest cleanup's output and result, including manual runs |
| `project-cleanup now [DIR]` | run now, even when in use or paused; wait and return the command's exit code |
| `project-cleanup forget [DIR]` | remove the registration and its log; loading the hook again registers it again |
| `project-cleanup pause [DIR]` | stop automatic cleanup; activity and manual runs keep it paused |
| `project-cleanup resume [DIR]` | unpause and restart the idle countdown |
| `project-cleanup postpone [DIR]` | restart the countdown without changing pause |
| `project-cleanup docker-stop` | stop the Compose containers whose project directory is inside the current one |

`docker-stop` stops containers without removing them or their volumes. It
does not start Docker if the daemon is off. To remove containers instead,
use `docker compose down`. Named volumes remain by default.

## Status and state

`status --json` returns `now` and a `projects` array (empty if none). Each row
contains `path`, `name`, `delay`, `delay_seconds`, `last_seen`, `state`,
`due_at`, `due_in`, `paused`, `running`, `result`, `exit_code` and `last_run`.
Timestamps are Unix seconds. `due_at` and `due_in` are null except when waiting
(`due_in`) or ready (`due`). `paused` and `running` are separate flags: for
example, a paused project can also be `in_use`. The most recent `result`
(`cleaned` or `failed`), exit code and run time survive fresh activity. Unknown
values are null.

The [package](../pkgs/project-cleanup/) stores its registry and last-run logs in
`$XDG_STATE_HOME/project-cleanup` (default `~/.local/state/project-cleanup`).
The first write imports old `project` and `state` files into `projects-v1.json`.
The old files are left untouched and no longer read. The registry is replaced
atomically. Registration and pause changes don't wait for a cleanup to finish.
Another scan or manual run reports a busy error rather than running twice.
An interrupted run is reported as failed with no exit code. Use
`journalctl --user -u project-cleanup` for earlier timer runs.

## Limits

- A program counts only if its working directory is inside the project. An
  editor started from `~` that opens project files does not.
- A shell left open in the project keeps it in use.
- A missing project is forgotten once its last recorded activity is over 30 days old.
- Containers started with plain `docker run` have no Compose label, so
  `docker-stop` doesn't find them.

<div align="right">

Updated by GPT-6.3 Astra

</div>
