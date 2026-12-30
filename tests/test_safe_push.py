import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class SafePushTest(unittest.TestCase):
    def test_real_git_push_and_remote_confirmation(self):
        script = Path(__file__).resolve().parents[1] / "scripts/safe_push.py"
        with tempfile.TemporaryDirectory() as tmp:
            repo = Path(tmp) / "repo"
            remote = Path(tmp) / "remote.git"
            repo.mkdir()
            def git(*args):
                return subprocess.run(["git", *args], cwd=repo, text=True, capture_output=True, check=True)
            git("init", "-q", "-b", "feature")
            git("init", "--bare", "-q", str(remote))
            git("config", "user.name", "Test")
            git("config", "user.email", "test@example.com")
            (repo / "file").write_text("first")
            git("add", "file")
            git("commit", "-qm", "first")
            git("remote", "add", "origin", str(remote))
            git("config", "branch.feature.remote", "origin")
            git("config", "branch.feature.merge", "refs/heads/feature")
            hook = repo / ".git/hooks/pre-push"
            hook.write_text("#!/bin/sh\nexit 0\n")
            hook.chmod(0o755)
            worker = repo / ".git/stackem-background-gameplay.py"
            worker.write_text("print('background fixture')\n")
            result = subprocess.run(["python3", str(script)], cwd=repo, text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("Push confirmed", result.stdout)
            self.assertIn("Full gameplay running in background", result.stdout)
            self.assertEqual(git("rev-parse", "HEAD").stdout.strip(),
                             git("--git-dir", str(remote), "rev-parse", "refs/heads/feature").stdout.strip())
            (repo / "file").write_text("second")
            git("commit", "-qam", "second")
            reject = remote / "hooks/pre-receive"
            reject.write_text("#!/bin/sh\nexit 1\n")
            reject.chmod(0o755)
            result = subprocess.run(["python3", str(script)], cwd=repo, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Push failed", result.stderr)
            self.assertNotIn("Push confirmed", result.stdout)

    def test_reports_confirmed_push_and_connection_failure(self):
        script = Path(__file__).resolve().parents[1] / "scripts/safe_push.py"
        with tempfile.TemporaryDirectory() as tmp:
            hook = Path(tmp) / "hook"
            hook.write_text("#!/bin/sh\nexit ${PREPARE_FAIL:-0}\n")
            hook.chmod(0o755)
            fake = Path(tmp) / "git"
            fake.write_text('''#!/usr/bin/env python3
import os, sys
args = sys.argv[1:]
if args[:2] == ["symbolic-ref", "--quiet"]: print("feature")
elif args[:2] == ["rev-parse", "--git-path"]: print(os.environ["TEST_HOOK"])
elif args[:2] == ["rev-parse", "--git-common-dir"]: print(os.environ["TEST_DIR"])
elif args[:2] == ["rev-parse", "--show-toplevel"]: print(os.environ["TEST_DIR"])
elif args[:1] == ["rev-parse"]: print("a" * 40)
elif args[:1] == ["config"]:
    values = {"branch.feature.remote": "origin", "branch.feature.merge": "refs/heads/feature", "remote.origin.url": "git@github.com:arjuna-dev/stackem.git"}
    if args[-1] in values: print(values[args[-1]])
    else: sys.exit(1)
elif args[:1] == ["push"]:
    assert "ServerAliveInterval=30" in os.environ["GIT_SSH_COMMAND"]
    sys.exit(int(os.environ.get("PUSH_FAIL", "0")))
elif args[:1] == ["ls-remote"]:
    if os.environ.get("REMOTE_FAIL"): sys.exit(1)
    print(os.environ.get("REMOTE_OID", "a" * 40) + "\\trefs/heads/feature")
else: sys.exit(2)
''')
            fake.chmod(0o755)
            (Path(tmp) / "stackem-background-gameplay.py").write_text("print('background fixture')\n")
            env = {**os.environ, "PATH": tmp + os.pathsep + os.environ["PATH"], "TEST_HOOK": str(hook), "TEST_DIR": tmp}
            env.pop("GIT_SSH_COMMAND", None)
            result = subprocess.run(["python3", str(script)], env=env, text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("confirmed", result.stdout.lower())
            self.assertIn("Full gameplay running in background", result.stdout)
            self.assertIn("https://github.com/arjuna-dev/stackem/commit/" + "a" * 40 + "/checks", result.stdout)
            result = subprocess.run(["python3", str(script)], env={**env, "PREPARE_FAIL": "1"}, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("No connection was opened", result.stderr)
            result = subprocess.run(["python3", str(script)], env={**env, "PUSH_FAIL": "1"}, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("failed", (result.stdout + result.stderr).lower())
            self.assertIn("origin/feature is at " + "a" * 40, result.stderr)
            result = subprocess.run(["python3", str(script)], env={**env, "PUSH_FAIL": "1", "REMOTE_OID": "b" * 40}, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("origin/feature is at " + "b" * 40, result.stderr)
            result = subprocess.run(["python3", str(script)], env={**env, "PUSH_FAIL": "1", "REMOTE_FAIL": "1"}, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("Could not confirm origin/feature", result.stderr)
            result = subprocess.run(["python3", str(script)], env={**env, "REMOTE_OID": "b" * 40}, text=True, capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("could not be confirmed", result.stderr)
