import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class GitPushShellTest(unittest.TestCase):
    def test_push_is_routed_only_for_enabled_repositories(self):
        source = Path(__file__).resolve().parents[1] / "scripts/git_push.zsh"
        with tempfile.TemporaryDirectory() as tmp:
            git = Path(tmp) / "git"
            git.write_text('''#!/bin/sh
if [ "$1" = config ]; then [ "$ENABLED" = 1 ] && echo true; exit; fi
printf '%s\\n' "$*"
''')
            git.chmod(0o755)
            env = {**os.environ, "PATH": tmp + os.pathsep + os.environ["PATH"], "ENABLED": "1"}
            def run(command, settings=env):
                return subprocess.check_output(["zsh", "-f", "-c", 'source "$1"; ' + command, "zsh", str(source)], env=settings, text=True).strip()
            self.assertEqual(run("git push"), "safe-push")
            self.assertEqual(run("git status"), "status")
            self.assertEqual(run("git push origin other"), "push origin other")
            self.assertEqual(run("git push", {**env, "ENABLED": "0"}), "push")
