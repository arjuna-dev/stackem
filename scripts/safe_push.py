#!/usr/bin/env python3
"""Push the current branch with SSH keepalives and verify the remote tip."""
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path


def output(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


def config(key):
    result = subprocess.run(["git", "config", "--get", key], capture_output=True, text=True)
    return result.stdout.strip() if result.returncode == 0 else ""


def main():
    try:
        branch = output("symbolic-ref", "--quiet", "--short", "HEAD")
        commit = output("rev-parse", "--verify", "HEAD^{commit}")
    except subprocess.CalledProcessError:
        print("Push failed: check that you are on a branch with a commit.", file=sys.stderr)
        return 1
    ref = "refs/heads/" + branch
    if (config("push.default") not in ("", "simple") or
            config(f"branch.{branch}.remote") != "origin" or
            config(f"branch.{branch}.merge") != ref or
            config(f"branch.{branch}.pushRemote") not in ("", "origin") or
            config("remote.pushDefault") not in ("", "origin") or
            config("remote.origin.push")):
        print("Push stopped: this branch has custom push settings. Use an explicit git push command after preparing its commit.", file=sys.stderr)
        return 1
    try:
        hook = output("rev-parse", "--git-path", "hooks/pre-push")
        print(f"Checking {commit[:10]} before connecting to origin.", flush=True)
        prepared = subprocess.run([hook, "--prepare", commit])
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"Push failed: cannot run the installed pre-push hook: {error}", file=sys.stderr)
        return 1
    if prepared.returncode:
        print("Push failed: quick checks did not pass. No connection was opened.", file=sys.stderr)
        return prepared.returncode
    env = os.environ.copy()
    ssh = env.get("GIT_SSH_COMMAND")
    if not ssh:
        ssh = config("core.sshCommand") or "ssh"
    env["GIT_SSH_COMMAND"] = ssh + " -o ServerAliveInterval=30 -o ServerAliveCountMax=10"
    print(f"Pushing {branch} at {commit[:10]} to origin.", flush=True)
    result = subprocess.run(["git", "push", "origin", f"{commit}:{ref}"], env=env)
    if result.returncode:
        print("Push failed. Checking the remote branch before you retry.", file=sys.stderr)
        remote = subprocess.run(["git", "ls-remote", "--exit-code", "origin", ref],
                                env=env, capture_output=True, text=True)
        tips = [parts[0] for line in remote.stdout.splitlines()
                if len(parts := line.split()) == 2 and parts[1] == ref]
        if remote.returncode == 0 and len(tips) == 1:
            print(f"origin/{branch} is at {tips[0]}.", file=sys.stderr)
        else:
            print(f"Could not confirm origin/{branch}. Check the connection and retry.", file=sys.stderr)
        return result.returncode
    result = subprocess.run(["git", "ls-remote", "--exit-code", "origin", ref],
                            env=env, capture_output=True, text=True)
    if result.returncode or not any(line.split() == [commit, ref] for line in result.stdout.splitlines()):
        print("Push completed, but the remote branch tip could not be confirmed. Check origin before pulling.", file=sys.stderr)
        return 1
    print(f"Push confirmed: origin/{branch} is at {commit}.")
    try:
        common = Path(output("rev-parse", "--git-common-dir")).resolve()
        repo = Path(output("rev-parse", "--show-toplevel"))
        worker = common / "stackem-background-gameplay.py"
        if not worker.is_file():
            raise FileNotFoundError(worker)
        runs = common / "stackem-gameplay"
        runs.mkdir(parents=True, exist_ok=True)
        destination = Path(tempfile.mkdtemp(prefix=commit[:10] + "-", dir=runs))
        try:
            terminal = open("/dev/tty", "w")
        except OSError:
            terminal = open(os.devnull, "w")
        try:
            subprocess.Popen([sys.executable, str(worker), str(repo), commit, str(destination)],
                             stdin=subprocess.DEVNULL, stdout=terminal, stderr=terminal,
                             start_new_session=True, close_fds=True)
        finally:
            terminal.close()
        print(f"Full gameplay running in background. Status: {destination / 'status.txt'}")
        print(f"Gameplay log: {destination / 'gameplay.log'}")
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"Push confirmed, but full gameplay could not start: {error}", file=sys.stderr)
        return 1
    remote_url = config("remote.origin.url")
    github = re.fullmatch(r"(?:git@github\.com:|https://github\.com/)([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+?)(?:\.git)?/?", remote_url)
    if github:
        print(f"Checks for this commit: https://github.com/{github.group(1)}/commit/{commit}/checks")
    return 0


if __name__ == "__main__":
    sys.exit(main())
