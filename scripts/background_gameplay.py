#!/usr/bin/env python3
"""Run full gameplay against one commit and save a durable result."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def main(repo, commit, destination):
    destination.mkdir(parents=True, exist_ok=True)
    log = destination / "gameplay.log"
    status = destination / "status.txt"
    status.write_text(f"RUNNING {commit}\n")
    env = os.environ.copy()
    for key in list(env):
        if key.startswith("GIT_"):
            env.pop(key)
    passed = False
    with log.open("w") as output:
        try:
            with tempfile.TemporaryDirectory(prefix="stackem-gameplay-") as tmp:
                project = Path(tmp) / "game"
                def run(*args, cwd=None):
                    subprocess.run(args, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                                   stdout=output, stderr=subprocess.STDOUT, check=True)
                run("git", "clone", "--quiet", "--no-checkout", "--local", str(repo), str(project))
                run("git", "checkout", "--quiet", "--detach", commit, cwd=project)
                try:
                    run(env.get("GODOT", "godot"), "--headless", "--import", "--quiet", cwd=project)
                    run(sys.executable, "scripts/dev_console.py", "--full", cwd=project)
                    passed = True
                finally:
                    report = project / ".console"
                    if report.is_dir():
                        shutil.copytree(report, destination / "report", dirs_exist_ok=True)
        except (OSError, subprocess.CalledProcessError) as error:
            print(error, file=output)
    result = "PASS" if passed else "FAIL"
    status.write_text(f"{result} {commit}\n")
    print(f"\n===== GAMEPLAY {result}: {commit[:10]} =====\nLog: {log}\nReport: {destination / 'report/tests.html'}", flush=True)
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main(Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3])))
