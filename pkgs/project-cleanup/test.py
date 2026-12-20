import json
import os
import shlex
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

HOOK = Path(sys.argv[1]).read_text().replace("{{pkgs.nix-direnv}}", sys.argv[2])
CLI = Path(shutil.which("project-cleanup"))


class CleanupTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.home = Path(temporary.name).resolve()
        self.project = self.home / "a project [1]"
        self.project.mkdir()
        self.root = self.home / "state/project-cleanup"
        config = self.home / ".config/direnv"
        config.mkdir(parents=True)
        (config / "direnvrc").write_text(HOOK.replace("{{pkgs.project-cleanup}}", str(CLI.parent.parent)))
        self.env = {
            "HOME": str(self.home), "XDG_STATE_HOME": str(self.home / "state"),
            "PATH": os.environ["PATH"], "TMPDIR": str(self.home),
            "DBUS_SESSION_BUS_ADDRESS": f"unix:path={self.home}/no-bus",
        }

    def invoke(self, *args, code=0, program=CLI):
        run = subprocess.run(
            [program, *args], check=False, cwd=self.home, env=self.env, capture_output=True, text=True, timeout=10,
        )
        self.assertEqual(run.returncode, code, (args, run.stdout, run.stderr))
        return run.stderr if code else run.stdout

    def configure(self, command, delay="1h"):
        text = f"cleanup_on_idle {delay} {shlex.quote(command)}" if command else "export OTHER=1"
        (self.project / ".envrc").write_text(text + "\n")
        self.invoke("allow", self.project, program="direnv")
        self.invoke("exec", self.project, "true", program="direnv")

    def status(self):
        data = json.loads(self.invoke("status", "--json"))
        self.assertIsInstance(data["now"], int)
        return data["projects"]

    def test_empty_and_invalid_input(self):
        self.assertEqual(self.status(), [])
        self.invoke("scan", "--dry-run")
        self.invoke("register", self.project, "1h30", code=1)
        self.invoke("status", "--json", "unexpected", code=2)
        self.invoke("scan", "--dry", code=2)
        self.assertFalse(self.root.exists())

    def test_legacy_migration(self):
        for index, state in enumerate(("cleaned", "failed", "paused", "pending")):
            directory = self.root / str(index)
            directory.mkdir(parents=True)
            path = self.home / str(index)
            path.mkdir()
            (directory / "project").write_text(f"1h30m\n{path}\n")
            (directory / "state").write_text(f"1000 {state}\n")
        rows = self.status()
        self.assertEqual([p["state"] for p in rows], ["cleaned", "failed", "paused", "due"])
        self.assertEqual([p["result"] for p in rows], ["cleaned", "failed", None, None])
        self.assertTrue(all(p["last_run"] is None and not p["running"] for p in rows))
        self.assertEqual((rows[3]["due_at"], rows[3]["due_in"]), (6400, 0))
        self.invoke("register", self.home / "2", "2h")
        migrated = self.status()
        self.assertEqual(migrated[:2], rows[:2])
        self.assertEqual(migrated[2]["delay_seconds"], 7200)
        self.assertTrue(migrated[2]["paused"])
        self.invoke("forget", self.home / "1")
        self.assertEqual(len(self.status()), 3)

    def test_pause_and_outcome_survive_activity(self):
        self.configure('echo done; pwd -P > location')
        self.invoke("pause", self.project)
        self.invoke("now", self.project)
        self.assertEqual((self.project / "location").read_text().strip(), str(self.project))
        row, = self.status()
        self.assertEqual((row["paused"], row["state"], row["result"], row["exit_code"]), (True, "paused", "cleaned", 0))
        self.assertIsInstance(row["last_run"], int)
        self.configure("echo custom-output; exit 64", "0s")
        self.assertIn("exit code 64", self.invoke("now", self.project, code=64))
        self.assertIn("custom-output", self.invoke("logs", self.project))
        self.invoke("postpone", self.project)
        self.invoke("scan")
        row, = self.status()
        self.assertEqual((row["paused"], row["result"], row["exit_code"]), (True, "failed", 64))
        self.invoke("resume", self.project)
        row, = self.status()
        self.assertEqual((row["paused"], row["state"], row["result"]), (False, "due", "failed"))

    def test_exact_missing_path_does_not_forget_parent(self):
        self.invoke("register", self.home, "1h")
        self.invoke("register", self.project, "1h")
        self.project.rmdir()
        self.assertIn("missing", self.invoke("explain", self.project))
        self.invoke("now", self.project, code=1)
        self.invoke("forget", self.project / "nonexistent", code=1)
        self.invoke("forget", self.project)
        row, = self.status()
        self.assertEqual(row["path"], str(self.home))

    def test_replaced_directory_never_runs_elsewhere(self):
        self.configure("touch ran")
        moved = self.home / "other"
        self.project.rename(moved)
        self.project.symlink_to(moved)
        (moved / ".envrc").write_text("touch loaded; cleanup_on_idle 1h 'touch ran'\n")
        self.invoke("allow", moved, program="direnv")
        self.assertIn("points elsewhere", self.invoke("now", self.project, code=1))
        self.assertFalse((moved / "loaded").exists())
        self.assertFalse((self.home / "ran").exists())
        self.assertEqual(self.status()[0]["result"], "failed")

    def test_denied_envrc_and_opt_out_are_distinct(self):
        self.configure("touch ran")
        self.invoke("deny", self.project, program="direnv")
        self.invoke("now", self.project, code=1)
        self.assertFalse((self.project / "ran").exists())
        self.assertEqual(self.status()[0]["state"], "failed")
        self.configure(None)
        self.env["PROJECT_CLEANUP"] = "touch ran"
        self.invoke("now", self.project)
        self.assertFalse((self.project / "ran").exists())
        self.assertEqual(self.status(), [])

    def test_no_fallback_to_parent_envrc(self):
        (self.home / ".envrc").write_text("cleanup_on_idle 1h 'touch ran'\n")
        self.invoke("allow", self.home, program="direnv")
        self.configure("touch ran")
        (self.project / ".envrc").unlink()
        self.invoke("now", self.project)
        self.assertFalse((self.project / "ran").exists())
        self.assertEqual(self.status(), [])

    def test_scan_once_per_activity_and_dry_run(self):
        self.configure("echo run >> runs; exit 7", "0s")
        runs = self.project / "runs"
        before = {p: (p.read_bytes(), p.stat().st_mtime_ns) for p in self.root.iterdir()}
        self.assertIn("would clean", self.invoke("scan", "--dry-run"))
        self.assertEqual(before, {p: (p.read_bytes(), p.stat().st_mtime_ns) for p in self.root.iterdir()})
        self.assertFalse(runs.exists())
        self.invoke("scan", code=1)
        self.invoke("scan")
        self.assertEqual(runs.read_text(), "run\n")
        self.assertEqual(self.status()[0]["state"], "failed")
        self.invoke("register", self.project, "0s")
        self.invoke("scan", code=1)
        self.assertEqual(runs.read_text(), "run\nrun\n")

    def test_active_process_and_paused(self):
        self.configure("touch ran", "0s")
        child = self.project / "child"
        child.mkdir()
        self.invoke("pause", child)
        with subprocess.Popen(["sleep", "30"], env=self.env, cwd=child) as sleeper:
            try:
                row, = self.status()
                self.assertEqual((row["state"], row["paused"]), ("in_use", True))
                explanation = self.invoke("explain", child)
                for item in (str(sleeper.pid), "sleep", str(child), "paused"):
                    self.assertIn(item, explanation)
                self.invoke("scan")
                self.invoke("resume", child)
                self.invoke("scan")
                self.assertFalse((self.project / "ran").exists())
            finally:
                sleeper.terminate()

    def cleanup_start(self):
        self.configure("touch started; while [[ ! -e release ]]; do sleep 0.05; done")
        run = subprocess.Popen([CLI, "now", self.project], cwd=self.home, env=self.env)
        self.addCleanup(run.wait, timeout=5)
        self.addCleanup((self.project / "release").touch)
        for _ in range(200):
            if (self.project / "started").exists() or run.poll() is not None:
                break
            time.sleep(0.025)
        self.assertTrue((self.project / "started").exists())
        self.assertTrue(self.status()[0]["running"])
        return run

    def test_interrupted_runner(self):
        run = self.cleanup_start()
        run.kill()
        run.wait(timeout=5)
        self.invoke("now", self.project, code=1)
        (self.project / "release").touch()
        for _ in range(50):
            row, = self.status()
            if not row["running"]:
                break
            time.sleep(0.025)
        self.assertEqual((row["state"], row["result"], row["exit_code"]), ("failed", "failed", None))

    def test_concurrent_changes_and_registration(self):
        run = self.cleanup_start()
        self.invoke("now", self.project, code=1)
        self.invoke("forget", self.project, code=1)
        self.invoke("pause", self.project)
        self.assertTrue(self.status()[0]["paused"])
        self.invoke("resume", self.project)
        self.invoke("register", self.project, "2h")
        (self.project / "release").touch()
        self.assertEqual(run.wait(timeout=5), 0)
        row, = self.status()
        self.assertEqual((row["running"], row["paused"], row["delay"], row["result"]), (False, False, "2h", "cleaned"))
        self.assertEqual(self.status()[0]["state"], "due_in")


unittest.main(argv=[sys.argv[0]])
