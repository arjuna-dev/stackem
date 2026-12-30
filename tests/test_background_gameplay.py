import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class BackgroundGameplayTest(unittest.TestCase):
    def test_uses_committed_runner_and_reports_pass_and_fail(self):
        script = Path(__file__).resolve().parents[1] / "scripts/background_gameplay.py"
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            repo.mkdir()
            def git(*args):
                return subprocess.check_output(["git", *args], cwd=repo, text=True).strip()
            git("init", "-q")
            git("config", "user.name", "Test")
            git("config", "user.email", "test@example.org")
            (repo / "scripts").mkdir()
            runner = repo / "scripts/dev_console.py"
            runner.write_text("import sys\nassert '--full' in sys.argv\nprint('committed gameplay')\n")
            git("add", "scripts")
            git("commit", "-qm", "fixture")
            commit = git("rev-parse", "HEAD")
            runner.write_text("raise SystemExit('uncommitted change')\n")
            out = Path(tmp) / "result"
            env = {**os.environ, "GODOT": "true"}
            result = subprocess.run(["python3", str(script), str(repo), commit, str(out)], env=env, text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("PASS", result.stdout)
            self.assertIn("committed gameplay", (out / "gameplay.log").read_text())
            self.assertIn("PASS", (out / "status.txt").read_text())
            result = subprocess.run(["python3", str(script), str(repo), "invalid", str(out)], env=env, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("FAIL", result.stdout)
            self.assertIn("FAIL", (out / "status.txt").read_text())
