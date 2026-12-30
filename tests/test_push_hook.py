import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class PushHookTest(unittest.TestCase):
    def test_push_checks_committed_files_and_rejects_failure(self):
        hook = Path(__file__).resolve().parents[1] / ".githooks/pre-push"
        self.assertTrue(hook.is_file(), "Missing gameplay push hook")
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "game"
            remote = Path(tmp) / "remote.git"
            env = {k:v for k,v in os.environ.items() if not k.startswith("GIT_")}
            env["GODOT"] = "true"

            def git(*args, check=True):
                return subprocess.run(["git", "-C", str(repo), *args], env=env,
                                      capture_output=True, text=True, check=check, timeout=30)

            repo.mkdir()
            git("init", "-q")
            git("init", "--bare", str(remote))
            git("config", "core.hooksPath", ".git/hooks")
            shutil.copy(hook, repo / ".git/hooks/pre-push")
            (repo / "scripts").mkdir()
            runner = repo / "scripts/dev_console.py"
            runner.write_text("import sys\nassert '--full' not in sys.argv\nprint('Rejected fixture')\nsys.exit(1)\n")
            git("add", "scripts")
            def commit():
                git("-c", "user.email=test@example.org", "-c", "user.name=Test",
                    "commit", "-am", "fixture")
            commit()
            runner.write_text("import sys\nassert '--full' not in sys.argv\nprint('Passed fixture')\n")
            args = ("push", str(remote), "HEAD:refs/heads/test")
            failed = git(*args, check=False)
            self.assertNotEqual(failed.returncode, 0)
            self.assertIn("git safe-push", failed.stderr + failed.stdout)
            oid = git("rev-parse", "HEAD").stdout.strip()
            failed = subprocess.run([str(repo / ".git/hooks/pre-push"), "--prepare", oid], cwd=repo, env=env, capture_output=True, text=True)
            self.assertNotEqual(failed.returncode, 0)
            self.assertIn("Rejected fixture", failed.stderr + failed.stdout)
            commit()
            oid = git("rev-parse", "HEAD").stdout.strip()
            prepared = subprocess.run([str(repo / ".git/hooks/pre-push"), "--prepare", oid], cwd=repo, env=env, capture_output=True, text=True)
            self.assertEqual(prepared.returncode, 0, prepared.stderr)
            self.assertIn("Passed fixture", prepared.stdout + prepared.stderr)
            cached = subprocess.run([str(repo / ".git/hooks/pre-push"), "--prepare", oid], cwd=repo, env=env, capture_output=True, text=True)
            self.assertEqual(cached.returncode, 0, cached.stderr)
            self.assertIn("already passed", cached.stdout)
            self.assertNotIn("Passed fixture", cached.stdout)
            result = git(*args)
            self.assertNotIn("Passed fixture", result.stderr + result.stdout)
            git("push", str(remote), ":refs/heads/test")
