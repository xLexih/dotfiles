import fcntl
import hashlib
import json
import os
import re
import time
from contextlib import contextmanager
from dataclasses import asdict, dataclass
from pathlib import Path

ROOT = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "project-cleanup"
REGISTRY = ROOT / "projects-v1.json"
RUN_LOCK = ROOT / "lock"
UNITS = {"s": 1, "m": 60, "h": 3600, "d": 86400}


def delay_seconds(delay):
    if not isinstance(delay, str) or not re.fullmatch(r"(?:[0-9]+[smhd])+", delay):
        raise ValueError(f"invalid delay {delay!r}, expected e.g. 30m, 2h, 1d or 1h30m")
    return sum(int(n) * UNITS[unit] for n, unit in re.findall(r"([0-9]+)([smhd])", delay))


@dataclass
class Project:
    path: str
    delay: str
    last_seen: int
    paused: bool = False
    pending: bool = True
    result: str | None = None
    exit_code: int | None = None
    last_run: int | None = None
    started: int | None = None

    def __post_init__(self):
        delay_seconds(self.delay)
        if not (
            isinstance(self.path, str) and os.path.isabs(self.path)
            and isinstance(self.paused, bool) and isinstance(self.pending, bool)
            and type(self.last_seen) is int and self.last_seen >= 0
            and self.result in (None, "cleaned", "failed")
            and (self.pending or self.result or self.started is not None)
            and all(t is None or type(t) is int for t in (self.started, self.last_run, self.exit_code))
        ):
            raise ValueError(f"invalid project state: {self.path!r}")

    @property
    def log(self):
        key = hashlib.sha256(os.fsencode(self.path)).hexdigest()
        return ROOT / f"{key}.log"

    def seen(self, now):
        self.last_seen = now
        self.pending = True

    def finish(self, code):
        self.result = "cleaned" if code == 0 else "failed"
        self.exit_code = code
        self.last_run = self.started if code is None else int(time.time())
        self.started = None

    def status(self, now, active):
        delay = delay_seconds(self.delay)
        due_at = due_in = None
        if self.started is not None:
            state = "running"
        elif not os.path.isdir(self.path):
            state = "missing"
        elif active:
            state = "in_use"
        elif self.paused:
            state = "paused"
        elif not self.pending:
            state = self.result
        else:
            due_at = self.last_seen + delay
            due_in = max(0, due_at - now)
            state = "due_in" if due_in else "due"
        return {
            "path": self.path,
            "name": os.path.basename(self.path),
            "state": state,
            "delay": self.delay,
            "delay_seconds": delay,
            "last_seen": self.last_seen,
            "due_at": due_at,
            "due_in": due_in,
            "paused": self.paused,
            "running": self.started is not None,
            "result": self.result,
            "exit_code": self.exit_code,
            "last_run": self.last_run,
        }


def legacy_load():
    for directory in ROOT.iterdir():
        info = directory / "project"
        if not info.is_file():
            continue
        delay, path = info.read_text().splitlines()
        state = info.with_name("state")
        if state.exists():
            last, status = state.read_text().split()
            if status not in {"pending", "cleaned", "failed", "paused"}:
                raise ValueError(f"invalid legacy status in {state}")
        else:
            last, status = int(time.time()), "pending"
        result = status if status in ("cleaned", "failed") else None
        yield Project(path, delay, int(last), status == "paused", result is None, result)


def lock_try(file):
    try:
        fcntl.flock(file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return True
    except BlockingIOError:
        return False


def projects_load():
    if not REGISTRY.exists():
        return {p.path: p for p in legacy_load()}
    try:
        records = json.loads(REGISTRY.read_text())
        if not isinstance(records, list):
            raise TypeError("expected an array")
        projects = [Project(**record) for record in records]
    except (ValueError, TypeError) as error:
        raise ValueError(f"invalid registry {REGISTRY}: {error}") from error
    for project in projects:
        if project.started is not None:
            with RUN_LOCK.open() as lock:
                if lock_try(lock):
                    project.finish(None)
    return {p.path: p for p in projects}


@contextmanager
def registry(*, write=False):
    if write:
        ROOT.mkdir(mode=0o700, parents=True, exist_ok=True)
        if not REGISTRY.exists():
            ROOT.chmod(0o700)
    elif not ROOT.exists():
        yield {}
        return
    fd = os.open(ROOT, os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX if write else fcntl.LOCK_SH)
        projects = projects_load()
        yield projects
        if write:
            temporary = REGISTRY.with_suffix(".tmp")
            temporary.write_text(json.dumps([asdict(p) for p in projects.values()]) + "\n")
            temporary.replace(REGISTRY)
    finally:
        os.close(fd)


@contextmanager
def execution():
    with RUN_LOCK.open("a") as lock:
        with registry(write=True):
            if not lock_try(lock):
                raise RuntimeError("a cleanup or scan is already running")
        yield lock.fileno()


def project_find(projects, directory):
    absolute = os.path.abspath(directory)
    if absolute in projects:
        return projects[absolute]
    path = Path(directory).resolve()
    if path.is_dir():
        for parent in (path, *path.parents):
            if str(parent) in projects:
                return projects[str(parent)]
    raise ValueError(f"no registered project at {directory}")


def register(directory, delay):
    delay_seconds(delay)
    path = os.path.realpath(directory, strict=True)
    if not os.path.isdir(path) or "\n" in path:
        raise ValueError(f"invalid project directory: {path!r}")
    with registry(write=True) as projects:
        now = int(time.time())
        if path in projects:
            project = projects[path]
            project.delay = delay
            project.seen(now)
        else:
            projects[path] = Project(path, delay, now)
