"""Exercise the current game in a disposable project and Nakama database."""
from concurrent.futures import ThreadPoolExecutor
import os
from pathlib import Path
import secrets
import shutil
import subprocess
import sys
import tempfile
import time
from urllib.request import ProxyHandler, build_opener

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / ".console" / "gameplay"


ROOM_MARKERS = (
    "Server reachable",
    "PASS Godot pieces with 2 clients",
    "PASS Godot pieces with 3 clients",
    "PASS Godot pieces with 4 clients",
    "Controlled collision passed",
    "PASS Godot height with 2 clients",
    "PASS Godot height with 3 clients",
    "PASS Godot height with 4 clients",
    "PASS Godot survival with 2 clients",
    "PASS Godot survival with 4 clients",
    "PASS Godot survival with 3 clients",
    "PASS Godot coop with 2 clients",
    "PASS Godot coop with 3 clients",
    "PASS Godot coop with 4 clients",
    "PASS Godot coop_high_rise with 2 clients",
    "PASS Godot coop_high_rise with 3 clients",
    "PASS Godot coop_high_rise with 4 clients",
    "PASS mixed client cosmetics preserve physics and synchronization",
    "Room scenarios passed",
)


def gameplay_timeout(label):
    # GitHub's software renderer needs more time for the full-resolution movie.
    return 900 if label == "replay" and os.environ.get("CI") == "true" else 360


def failure_reason(code, output, markers):
    missing = [marker for marker in markers if marker not in output]
    errors = sum("ERROR:" in line for line in output.splitlines())
    if code or errors or missing:
        return f"Exit {code}, {errors} engine errors. Missing {missing}"
    return ""


def set_profile(project, name):
    (project / "override.cfg").write_text(
        f'[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="{name}"\n'
        '[display]\nwindow/size/mode=0\n')


def clock_project(project, env, count):
    # Godot resolves user://shader_cache from the project override at startup.
    # Copy the imported project so parallel renderers never rewrite one override.
    profile = f"{env['STACKEM_TEST_PROFILE']}-clock{count}"
    isolated = shutil.copytree(project, project.parent / f"clock{count}")
    set_profile(isolated, profile)
    return isolated, dict(env, STACKEM_TEST_PROFILE=profile, STACKEM_CAPTURE="")


def run_full(*, clocks=False):
    OUT.mkdir(parents=True, exist_ok=True)
    name = "stackemtest" + secrets.token_hex(6)
    folder = OUT / name
    folder.mkdir()
    rows = []
    engine = os.environ.get("GODOT", "godot")
    with tempfile.TemporaryDirectory() as tmp:
        project = Path(tmp) / "game"
        project.mkdir()
        paths = subprocess.check_output(["git", "ls-files", "-co", "--exclude-standard", "-z"], cwd=ROOT)
        for path in paths.decode().split("\0"):
            src = ROOT / path
            if path.startswith("collision-experiments/"):
                continue
            if src.is_file() and src.suffix in {".gd", ".tscn", ".tres", ".godot", ".svg", ".png", ".jpg", ".ogg", ".wav", ".ttf", ".obj", ".glb", ".json", ".uid", ".gdshader", ".cfg"}:
                dst = project / path
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(src, dst)
        set_profile(project, name)
        env = dict(os.environ, STACKEM_CAPTURE="", STACKEM_TEST_PROFILE=name)
        compose = ["docker", "compose", "-p", name, "--env-file", ".env.example",
                   "-f", "docker-compose.yml", "-f", str(Path(tmp) / "test.yml")]
        Path(tmp, "test.yml").write_text('services:\n  nakama:\n    ports: !override\n      - "127.0.0.1::7350"\n')
        for line in (ROOT / ".env.example").read_text().splitlines():
            key, _, value = line.partition("=")
            if value:
                env[key] = secrets.token_hex(32) if value.startswith("replace-") else value

        def check(label, cmd, markers=(), cwd=ROOT, timeout=180, process_env=None):
            print("Testing", label, flush=True)
            started = time.monotonic()
            row = dict(test="gameplay." + label, status="Failed", detail="Process failed")
            rows.append(row)
            row["directory"] = name
            try:
                result = subprocess.run(cmd, cwd=cwd, env=process_env or env, stdout=subprocess.PIPE,
                                        stderr=subprocess.STDOUT, text=True, timeout=timeout)
                (folder / (label + ".log")).write_text(result.stdout)
                failure = failure_reason(result.returncode, result.stdout, markers)
                if failure:
                    row["detail"] = failure
                    print(label, failure, folder / (label + ".log"), flush=True)
                    return False
                row.update(status="Passed", detail=f"{time.monotonic()-started:.1f} seconds")
                return True
            except (OSError, subprocess.TimeoutExpired) as exc:
                if isinstance(exc, subprocess.TimeoutExpired):
                    (folder / (label + ".log")).write_bytes(exc.stdout or b"")
                row["detail"] = type(exc).__name__
                return False

        def game(label, suite, markers, *args, rendered=False, resolution="960x540", separate_capture=False):
            captures = folder / label if separate_capture else folder
            if rendered:
                captures.mkdir(exist_ok=True)
            env["STACKEM_CAPTURE"] = str(captures) if rendered else ""
            flags = ["--windowed", "--resolution", resolution, "--audio-driver", "Dummy"] if rendered else ["--headless"]
            return check(label, [engine, *flags, "-s", f"scripts/validate_{suite}.gd", *args],
                         markers, project, gameplay_timeout(label))

        try:
            if not check("import", [engine, "--headless", "--import"], cwd=project):
                return rows
            if check("server", compose + ["up", "-d", "--wait"]):
                port = subprocess.check_output(compose + ["port", "nakama", "7350"], cwd=ROOT, env=env, text=True).strip()
                env["STACKEM_URL"] = "http://" + port
                if not port.startswith("127.0.0.1:"):
                    raise ValueError("Expected a local test server")
                client = build_opener(ProxyHandler({}))
                with client.open(env["STACKEM_URL"] + "/healthcheck", timeout=5) as response:
                    if response.status != 200:
                        raise ValueError("Server health check failed")
                if clocks:
                    with ThreadPoolExecutor(max_workers=3) as workers:
                        runs = []
                        for count in (2, 3, 4):
                            isolated, profile_env = clock_project(project, env, count)
                            markers = [f"PASS Godot {mode} with {count} clients"
                                       for mode in ("pieces", "height", "survival")]
                            cmd = [engine, "--windowed", "--resolution", "960x540",
                                   "--audio-driver", "Dummy", "-s", "scripts/validate_arena.gd",
                                   "--", "--rooms", "--clocks", str(count)]
                            runs.append(workers.submit(check, f"clock{count}", cmd,
                                                       [*markers, "Room scenarios passed"],
                                                       isolated, 420, profile_env))
                        for run in runs:
                            run.result()
                # Let real match clocks run while other clients play in separate rooms.
                with ThreadPoolExecutor(max_workers=1) as pool:
                    timers = pool.submit(check, "timers", ["node", "scripts/test_arena.mjs", "--expiry"],
                                         ["pieces expiry", "height expiry", "Survival 2 passed"], timeout=220)
                    check("protocol", ["node", "scripts/test_arena.mjs"], ["Sprint recovery", "Sky sequence", "Survival 4 passed"])
                    check("challenge_invites", [sys.executable, "scripts/test_challenges.py"], ["Challenge invites passed"])
                    game("rooms", "arena", ROOM_MARKERS, "--", "--rooms", rendered=True)
                    game("quick_restart", "quick_restart", ["Party invitations and repeated Quick Restart passed"],
                         rendered=True, resolution="1280x720", separate_capture=True)
                    game("save_resume_and_coop", "arena", ["Both solo buttons", "13 alternating", "Cooperative undo restored both boards", "PASS held-piece tower collapse shown to both players", "Arena integration passed"])
                    timers.result()
            check("cosmetics", [sys.executable, "scripts/test_cosmetics.py"],
                  ["PASS isolated cosmetics integration"])
            for width, height in [(1280, 720), (1024, 768)]:
                game(f"solo_{width}x{height}", "rendered_solo", ["Rendered all 12 campaign boards and both solo modes"],
                     "--", str(width), str(height), rendered=True, resolution=f"{width}x{height}")
                resolution = f"{width}x{height}"
                game(f"collection_{resolution}", "cosmetic_navigation", ["Cosmetic navigation passed"],
                     "--", str(width), str(height), rendered=True, resolution=resolution, separate_capture=True)
            game("tower_styles", "rendered_tower", ["Rendered tower styles and locked both finishes"],
                 "--", "--playtesting", rendered=True, resolution="1280x720", separate_capture=True)
            game("platforms", "rendered_platforms", ["PLATFORM RENDERS COMPLETE"],
                 "--", "--playtesting", rendered=True, resolution="1280x720", separate_capture=True)
            game("campaign_navigation", "campaign_flow", ["Campaign navigation passed"], rendered=True)
            game("replay", "collapse", ["PASS cinematic 2 pieces", "PASS cinematic 32 pieces", "Replay playback passed"], rendered=True)
        except (OSError, ValueError, subprocess.SubprocessError) as exc:
            rows.append(dict(test="gameplay.setup", status="Failed", detail=type(exc).__name__))
        finally:
            check("cleanup", compose + ["down", "-v"])
            base = Path.home() / "Library/Application Support" if sys.platform == "darwin" else Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
            profiles = [name]
            if clocks:
                profiles.extend(f"{name}-clock{count}" for count in (2, 3, 4))
            for profile in profiles:
                if (base / profile).is_dir():
                    shutil.rmtree(base / profile)
    return rows
