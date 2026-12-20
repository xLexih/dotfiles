import argparse
import json
import shutil
import subprocess
import sys
import time

from registry import ROOT, execution, project_find, register, registry
from runner import cleanup, docker_stop, processes, scan


def duration(seconds):
    seconds = max(0, seconds)
    if seconds < 60:
        return f"{seconds}s"
    if seconds < 3600:
        return f"{seconds // 60}m"
    if seconds < 86400:
        major, minor, units = seconds // 3600, seconds % 3600 // 60, "hm"
    else:
        major, minor, units = seconds // 86400, seconds % 86400 // 3600, "dh"
    return f"{major}{units[0]}" + (f"{minor}{units[1]}" if minor else "")


def state_text(row):
    state = row["state"].replace("_", " ")
    if row["due_in"]:
        state += " " + duration(row["due_in"])
    if row["paused"] and state != "paused":
        state += ", paused"
    return state


def outcome(row, now):
    text = row["result"] or "none recorded"
    if row["exit_code"] is not None:
        text += f" (exit {row['exit_code']})"
    if row["last_run"] is not None:
        text += f" {duration(now - row['last_run'])} ago"
    return text


def status(as_json):
    with registry() as projects:
        now = int(time.time())
    active = processes(projects)
    rows = [projects[p].status(now, p in active) for p in sorted(projects)]
    if as_json:
        print(json.dumps({"now": now, "projects": rows}))
    elif not rows:
        print('No registered projects. Add "cleanup_on_idle <delay> <command>" to an .envrc.')
    else:
        print(f"{'STATE':<18}  {'DELAY':<8}  {'LAST SEEN':<10}  {'LAST CLEANUP':<28}  PROJECT")
        for row in rows:
            seen = "now" if row["path"] in active else duration(now - row["last_seen"]) + " ago"
            print(f"{state_text(row):<18}  {row['delay']:<8}  {seen:<10}  {outcome(row, now):<28}  {row['path']}")


def explain(project):
    now = int(time.time())
    active = processes({project.path}, details=True).get(project.path, [])
    row = project.status(now, bool(active))
    print(f"{project.path}: {state_text(row)}")
    print(f"  Delay: {project.delay}")
    print("  Last seen: " + ("now" if active else duration(now - project.last_seen) + " ago"))
    print(f"  Last cleanup: {outcome(row, now)}")
    if active:
        print("  Active processes (PID, name, working directory):")
        for pid, name, cwd in active:
            print(f"    {pid:<7} {name:<16} {cwd}")


def change(action, directory):
    with registry(write=True) as projects:
        project = project_find(projects, directory)
        if action == "forget":
            if project.started is not None:
                raise ValueError(f"cannot forget {project.path} while cleanup is running")
            del projects[project.path]
            project.log.unlink(missing_ok=True)
            message = "forgot registration; its .envrc can register it again"
        elif action == "pause":
            project.paused = True
            message = "paused automatic cleanup"
        else:
            if action == "resume":
                project.paused = False
            project.seen(int(time.time()))
            message = f"restarted {project.delay} countdown"
            if project.paused:
                message += " (still paused)"
    print(f"project-cleanup: {project.path}: {message}")


def arguments():
    parser = argparse.ArgumentParser(
        prog="project-cleanup", description="Run a direnv project's cleanup command after it goes idle.",
        epilog="Opt in from .envrc: cleanup_on_idle 1h 'project-cleanup docker-stop'",
        allow_abbrev=False,
    )
    commands = parser.add_subparsers(dest="command", required=True)
    for command, help_text in {
        "explain": "show the cleanup decision and processes keeping a project active",
        "logs": "show the last cleanup's output",
        "now": "run cleanup now, even if paused or in use",
        "pause": "pause automatic cleanup",
        "resume": "resume automatic cleanup with a fresh countdown",
        "postpone": "restart the idle countdown",
        "forget": "unregister a project, even if its directory is gone",
    }.items():
        sub = commands.add_parser(command, help=help_text)
        sub.add_argument("directory", metavar="DIR", nargs="?", default=".", help="project or subdirectory (default .)")
    sub = commands.add_parser("status", help="list projects and their cleanup state", allow_abbrev=False)
    sub.add_argument("--json", action="store_true", help="print machine-readable status")
    sub = commands.add_parser("scan", help="record active projects and run due cleanups", allow_abbrev=False)
    sub.add_argument("--dry-run", action="store_true", help="show decisions without running or writing anything")
    sub = commands.add_parser("register", help="record activity from the direnv hook")
    sub.add_argument("directory", metavar="DIR")
    sub.add_argument("delay", metavar="DELAY")
    commands.add_parser("docker-stop", help="stop Compose containers belonging to this directory or its children")
    commands.add_parser("help", help="show this help")
    args = parser.parse_args()
    if args.command == "help":
        parser.print_help()
    return args


def main():
    args = arguments()
    match args.command:
        case "status":
            status(args.json)
        case "scan":
            if not ROOT.exists():
                return 0
            if args.dry_run:
                return scan()
            with execution() as lock:
                return scan(lock)
        case "register":
            register(args.directory, args.delay)
        case "docker-stop":
            docker_stop()
        case "pause" | "resume" | "postpone" | "forget":
            change(args.command, args.directory)
        case "explain" | "logs" | "now":
            with registry() as projects:
                project = project_find(projects, args.directory)
            if args.command == "now":
                with execution() as lock:
                    return cleanup(project.path, lock, manual=True)
            elif args.command == "explain":
                explain(project)
            elif project.log.exists():
                with project.log.open("rb") as log:
                    shutil.copyfileobj(log, sys.stdout.buffer)
            else:
                print(f"No cleanup log recorded for {project.path}.")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, RuntimeError, subprocess.CalledProcessError) as error:
        sys.exit(f"project-cleanup: {error}")
