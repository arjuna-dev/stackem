#!/usr/bin/env python3
"""Install the shared push workflow for all worktrees in this clone."""
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
common = Path(subprocess.check_output(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"], text=True).strip())
hook = Path(subprocess.check_output(["git", "rev-parse", "--path-format=absolute", "--git-path", "hooks/pre-push"], text=True).strip())
if hook.exists():
    existing = hook.read_bytes()
    checked_in = (root / ".githooks/pre-push").read_bytes()
    previous = subprocess.run(["git", "show", "HEAD:.githooks/pre-push"], capture_output=True)
    if existing != checked_in and (previous.returncode or existing != previous.stdout):
        raise SystemExit(f"Existing hook at {hook} differs from this project's hook. Review it before installing.")
hook.parent.mkdir(parents=True, exist_ok=True)
shutil.copy2(root / ".githooks/pre-push", hook)
hook.chmod(0o755)
shutil.copy2(root / "scripts/safe_push.py", common / "stackem-safe-push.py")
shutil.copy2(root / "scripts/background_gameplay.py", common / "stackem-background-gameplay.py")
subprocess.run(["git", "config", "--local", "alias.safe-push", '!python3 "$(git rev-parse --git-common-dir)/stackem-safe-push.py"'], check=True)
subprocess.run(["git", "config", "--local", "stackem.useSafePush", "true"], check=True)
print("Installed the pre-push workflow for this clone.")
