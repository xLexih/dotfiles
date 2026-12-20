import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from registry import registry

MISSING_TTL = 30 * 86400
COMMAND = """
fd=$3
exec {fd}>&- || exit 1
if [[ $(pwd -P) != "$1" || ! $DIRENV_FILE -ef .envrc || ! -v PROJECT_CLEANUP ]]; then
  echo 'project-cleanup: could not load the project hook; check direnv allow and direnvrc' >&2
  exit 1
fi
if [[ -z $PROJECT_CLEANUP ]]; then
  : > "$2" || exit 1
  exit 0
fi
set --
eval "$PROJECT_CLEANUP"
"""


def processes(projects, *, details=False):
    active = {}
    if not projects:
        return active
    for entry in Path("/proc").iterdir():
        if not entry.name.isdecimal() or int(entry.name) == os.getpid():
            continue
        try:
            cwd = (entry / "cwd").readlink()
            name = (entry / "comm").read_text(errors="replace").strip() if details else None
        except (FileNotFoundError, ProcessLookupError, PermissionError):
            continue
        for path in (cwd, *cwd.parents):
            if str(path) in projects:
                active.setdefault(str(path), []).append((entry.name, name, cwd))
    return active


def command_run(path, log, lock):
    if os.path.realpath(path, strict=True) != path:
        raise OSError(f"registered directory now points elsewhere: {path}")
    try:
        (Path(path) / ".envrc").stat()
    except FileNotFoundError:
        if os.path.isdir(path):
            return None
        raise
    env = dict(os.environ, PROJECT_CLEANUP_RUNNING=path, DIRENV_LOG_FORMAT="", PWD=path)
    env.pop("PROJECT_CLEANUP", None)
    with tempfile.TemporaryDirectory() as tmp:
        removed = Path(tmp) / "removed"
        command = [
            "timeout", "--kill-after=30s", "15m", "direnv", "exec", ".",
            "bash", "-c", COMMAND, "project-cleanup", path, removed, str(lock),
        ]
        run = subprocess.run(
            command, check=False, cwd=path, env=env, pass_fds=(lock,), stdout=log, stderr=subprocess.STDOUT,
        )
        if run.returncode == 0 and removed.exists():
            return None
        return run.returncode if run.returncode >= 0 else 128 - run.returncode


def notify(title, body, failed):
    urgency = "critical" if failed else "normal"
    try:
        subprocess.run(
            ["notify-send", "--app-name=project-cleanup", f"--urgency={urgency}", "--", title, body],
            timeout=5, check=True,
        )
    except (OSError, subprocess.SubprocessError) as error:
        print(f"project-cleanup: notification failed: {error}", file=sys.stderr)


def cleanup(path, lock, *, manual=False):
    if not manual:
        active = processes({path})
    with registry(write=True) as projects:
        project = projects.get(path)
        now = int(time.time())
        if not manual:
            if project is None:
                return 0
            if path in active:
                project.seen(now)
                return 0
            if project.status(now, False)["state"] != "due":
                return 0
        elif project is None or not os.path.isdir(path):
            raise ValueError(f"project is missing or no longer registered: {path}")
        project.pending = False
        project.started = now

    print(f"project-cleanup: cleaning {path}", flush=True)
    with project.log.open("w+b") as log:
        log.write(f"{time.ctime(now)}  {path}\n".encode())
        log.flush()
        try:
            code = command_run(path, log, lock)
        except OSError as error:
            log.write(f"{error}\n".encode())
            code = 1
        with registry(write=True) as projects:
            project = projects[path]
            if code is None:
                project.log.unlink()
            if code is None and not project.pending:
                del projects[path]
                message = f"{path} no longer calls cleanup_on_idle; unregistered"
            elif code is None:
                project.started = None
                message = f"{path} registered again during cleanup; kept registration"
            else:
                project.finish(code)
                message = f"cleaned {path}"
                if code:
                    message = f"cleanup of {path} failed: exit code {code}"
                    if code == 124:
                        message += " (15 minute timeout or command exit 124)"
        log.write(f"\nproject-cleanup: {message}\n".encode())
        log.seek(0)
        shutil.copyfileobj(log, sys.stderr.buffer if code else sys.stdout.buffer)
    if code is not None and not manual:
        name = os.path.basename(path)
        title = f"Cleanup of {name} failed" if code else f"Cleaned up {name}"
        notify(title, message, bool(code))
    return code or 0


def scan(lock=None):
    dry_run = lock is None
    with registry() as projects:
        paths = projects.keys()
    active = processes(paths)
    due = []
    now = int(time.time())
    with registry(write=not dry_run) as projects:
        for path in sorted(projects):
            project = projects[path]
            state = project.status(now, path in active)["state"]
            if state == "in_use":
                project.seen(now)
                action = "record activity"
            elif state == "missing" and now - project.last_seen > MISSING_TTL:
                del projects[path]
                if not dry_run:
                    project.log.unlink(missing_ok=True)
                action = "forget (missing)"
            elif state == "due":
                due.append(path)
                action = "clean"
            else:
                action = f"skip ({state})"
            if dry_run:
                print(f"would {action}: {path}")
    failed = False
    if not dry_run:
        for path in due:
            if cleanup(path, lock):
                failed = True
    return int(failed)


def docker_stop():
    service = subprocess.run(["systemctl", "is-active", "--quiet", "docker.service"], check=False)
    if service.returncode in (3, 4):
        return
    service.check_returncode()
    label = '{{.ID}}\t{{.Label "com.docker.compose.project.working_dir"}}'
    output = subprocess.check_output(["docker", "ps", "--format", label], text=True)
    roots = (Path.cwd(), Path(os.environ.get("PWD", ".")))
    ids = []
    for line in output.splitlines():
        container, _, directory = line.partition("\t")
        if directory and any(Path(directory).is_relative_to(root) for root in roots):
            ids.append(container)
    if ids:
        subprocess.run(["docker", "stop", *ids], check=True, stdout=subprocess.DEVNULL)
        print(f"project-cleanup: stopped {len(ids)} container(s)")
