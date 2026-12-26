"""Build public files from a clean dependency closure. Never upload anything."""
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
VERSION = "4.8.stable.official.6b1d9928d"
PUBLIC = {"index.html", "index.js", "index.wasm", "index.pck", "index.png",
          "index.icon.png", "index.apple-touch-icon.png",
          "index.audio.worklet.js", "index.audio.position.worklet.js"}
PRIVATE = re.compile(rb"-----BEGIN [A-Z ]*PRIVATE KEY-----\s+[A-Za-z0-9+/]{32}|gh[pousr]_[A-Za-z0-9]{36}|github_pat_|"
                     rb"AKIA[A-Z0-9]{16}|NETLIFY_AUTH_TOKEN|/Users/[^/]+/|/\.env\b|\.godot/editor/")
WEB_BACKEND = {"backend/client/nakama_auth.gd", "backend/client/nakama_leaderboards.gd"}


def require(ok, reason):
    if not ok:
        raise SystemExit(reason)


def run(project, *args):
    result = subprocess.run([GODOT, "--headless", "--path", str(project),
                             "--log-file", str(project.parent / "godot.log"), *args],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    errors = [line for line in result.stdout.splitlines()
              if "ERROR:" in line and "ret != noErr" not in line]
    require(not result.returncode and not errors, "Godot failed: " + "\n".join(errors[:6]))


def stage(project, revision):
    preset = (ROOT / "export_presets.cfg").read_text().split("[preset.2]\n")[-1]
    require(all(line in preset.splitlines() for line in [
        'name="Web"', 'platform="Web"', 'custom_features="playtesting"',
        "variant/thread_support=false", "variant/extensions_support=false",
        'html/custom_html_shell=""', 'html/head_include=""', 'custom_template/release=""',
        'include_filter=""', 'export_filter="all_resources"']), "Unsafe Web preset")
    preset = re.sub(r'^export_path=.*$', 'export_path=""', preset, flags=re.M)
    (project / "export_presets.cfg").write_text("[preset.0]\n" + preset.replace("[preset.2.options]", "[preset.0.options]"))
    config = (ROOT / "project.godot").read_text()
    config, count = re.subn(r'config/version="([^"]+)"', rf'config/version="\1+{revision}"', config)
    require(count == 1 and "[rendering]" in config, "Missing project settings")
    (project / "project.godot").write_text(config.replace("[rendering]", '[rendering]\nrenderer/rendering_method="gl_compatibility"'))
    pending = ["app.tscn", "default_bus_layout.tres", "icon.svg"]
    # Autoloads are startup dependencies even when accessed dynamically by UI.
    pending.extend(re.findall(r'="\*res://([^"]+)"', config))
    seen = set()
    while pending:
        name = pending.pop()
        if name in seen or name == "scripts/physics_flight_recorder.gd" or (name.startswith("backend/client/") and name not in WEB_BACKEND):
            continue
        seen.add(name)
        src = ROOT / name
        require(src.resolve() == src and not Path(name).is_absolute() and ".." not in Path(name).parts
                and (not name.startswith("backend/") or name in WEB_BACKEND)
                and not name.startswith(("scripts/validate", "tests/", "."))
                and (src.suffix in {".gd", ".tscn", ".tres", ".gdshader", ".png", ".svg", ".ogg", ".ttf", ".obj"}
                     or name in {"mode_rules.json","infinite_pieces.json","architecture_groups.json","piece_gaps.json","placement_samples.json"}), "Unapproved dependency: " + name)
        dest = project / name
        dest.parent.mkdir(exist_ok=True, parents=True)
        shutil.copyfile(src, dest)
        if src.suffix in {".gd", ".tscn", ".tres", ".gdshader"}:
            require(not PRIVATE.search(src.read_bytes()), "Check source for private data: " + name)
            pending.extend(re.findall(r'"res://([^"]+)"', src.read_text()))
    require(len([n for n in seen if n.endswith(".obj")]) > 100, "Missing polyhedra")


def validate():
    # Unused collision experiments and their materials aren't game dependencies.
    # Keep native-only clients, developer diagnostics and tests out of the release.
    suites = ("physics_hud", "infinite_live", "campaign_prototypes", "player_settings")
    with tempfile.TemporaryDirectory() as tmp:
        project = Path(tmp) / "test"
        project.mkdir()
        stage(project, "test")
        shutil.copyfile(ROOT / "project.godot", project / "project.godot")
        (project / "override.cfg").write_text(
            '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="Stackem-Validation"\n'
        )
        for suite in suites:
            name = f"scripts/validate_{suite}.gd"
            (project / name).parent.mkdir(exist_ok=True, parents=True)
            shutil.copyfile(ROOT / name, project / name)
        run(project, "--import")
        for flags in ([], ["--", "--playtesting"]):
            for suite in suites:
                if flags and suite == "physics_hud":
                    continue
                run(project, "--fixed-fps", "120", "--script", f"scripts/validate_{suite}.gd", *flags)
                print("Passed", suite, "playtesting" if flags else "developer", flush=True)


def export(out):
    require(not out.exists(), "Choose a new output folder")
    require(subprocess.check_output([GODOT, "--version"], text=True).strip() == VERSION, "Wrong Godot version")
    revision = subprocess.check_output(["git", "rev-parse", "--short=12", "HEAD"], cwd=ROOT, text=True).strip()
    if subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT):
        revision += "-local"
    with tempfile.TemporaryDirectory() as tmp:
        project = Path(tmp) / "source"
        site = Path(tmp) / "public"
        project.mkdir()
        site.mkdir()
        stage(project, revision)
        run(project, "--import")
        run(project, "--export-release", "Web", str(site / "index.html"))
        files = {p.name for p in site.iterdir()}
        require({"index.html", "index.js", "index.wasm", "index.pck"} <= files <= PUBLIC,
                "Unexpected export inventory " + str(files))
        for path in site.iterdir():
            require(path.is_file() and path.stat().st_size and not PRIVATE.search(path.read_bytes()),
                    "Public file check failed: " + path.name)
        pack = (site / "index.pck").read_bytes()
        require(all(marker in pack for marker in (b"_custom_features\x14\0\0\0\x04\0\0\0\x0b\0\0\0playtesting\0", b"gl_compatibility", b"runtime_transform_gizmo.gd", revision.encode())),
                "Build identity or playtesting flag missing")
        for marker in (b"backend/modules/", b"backend/client/nakama_socket", b"scripts/validate", b"scripts/benchmark",
                       b"physics_flight_recorder.gdc", b"physics_flight_recorder.gd.remap",
                       b"quick_play.cfg.remap", b"export_presets.cfg"):
            require(marker not in pack, "Disallowed content in pack")
        (site / "_headers").write_text("/*\n  Cache-Control: no-store\n  X-Content-Type-Options: nosniff\n/index.wasm\n  Content-Type: application/wasm\n")
        shutil.copytree(site, out)
        print("Verified restricted Web release", revision, out)


if __name__ == "__main__":
    if sys.argv[1] == "--validate":
        validate()
    else:
        export(Path(sys.argv[1]).resolve())
