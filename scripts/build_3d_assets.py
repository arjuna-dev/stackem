#!/usr/bin/env python3

import argparse
import hashlib
import json
import shutil
import struct
import subprocess
import sys
from pathlib import Path


COLLISION_SUFFIX = "-convcolonly"
PROJECT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SOURCE_ROOT = PROJECT_ROOT / "collision-experiments" / "collision-experiments" / "Animals_Pack"


def find_executable(explicit: str | None, candidates: list[str]) -> str:
    if explicit:
        path = Path(explicit).expanduser()
        if path.is_file():
            return str(path.resolve())
        resolved = shutil.which(explicit)
        if resolved:
            return resolved
        raise FileNotFoundError(f"Executable not found: {explicit}")

    for candidate in candidates:
        resolved = shutil.which(candidate)
        if resolved:
            return resolved
        if Path(candidate).is_file():
            return str(Path(candidate).resolve())
    raise FileNotFoundError(f"None of these executables were found: {candidates}")


def read_glb_json(path: Path) -> dict:
    with path.open("rb") as file:
        header = file.read(12)
        if len(header) != 12:
            raise ValueError("File is too short to be a GLB")
        magic, version, _length = struct.unpack("<4sII", header)
        if magic != b"glTF" or version != 2:
            raise ValueError("Not a glTF 2.0 binary")
        chunk_length, chunk_type = struct.unpack("<II", file.read(8))
        if chunk_type != 0x4E4F534A:
            raise ValueError("First GLB chunk is not JSON")
        return json.loads(file.read(chunk_length).decode("utf-8").rstrip("\x00 "))


def validate_asset(path: Path) -> dict:
    document = read_glb_json(path)
    nodes = document.get("nodes", [])
    mesh_nodes = [node for node in nodes if "mesh" in node]
    collision_nodes = [
        node
        for node in mesh_nodes
        if node.get("name", "").casefold().endswith(COLLISION_SUFFIX)
    ]
    visual_nodes = [node for node in mesh_nodes if node not in collision_nodes]
    if not visual_nodes:
        raise ValueError("No visible mesh nodes found")
    if not collision_nodes:
        raise ValueError(f"No nodes ending in {COLLISION_SUFFIX} found")

    content = path.read_bytes()
    return {
        "file": path.name,
        "bytes": len(content),
        "sha256": hashlib.sha256(content).hexdigest(),
        "visual_meshes": len(visual_nodes),
        "collision_hulls": len(collision_nodes),
    }


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Batch-build collision-ready Stack'em GLBs using CoACD and Blender."
    )
    parser.add_argument("--source-root", default=str(DEFAULT_SOURCE_ROOT))
    parser.add_argument("--output-directory", default="build/3d-assets")
    parser.add_argument("--work-directory", default="build/3d-assets-work")
    parser.add_argument("--names", nargs="*", default=[])
    parser.add_argument("--threshold", type=float, default=0.05)
    parser.add_argument("--max-hulls", type=int, default=-1)
    parser.add_argument(
        "--visual-decimate-ratio",
        type=float,
        default=1.0,
        help="Decimate visible meshes before export. 1.0 keeps original geometry.",
    )
    parser.add_argument(
        "--output-suffix",
        default="",
        help="Append a suffix to each exported asset name, for example -low.",
    )
    parser.add_argument("--blender")
    parser.add_argument("--coacd")
    parser.add_argument("--godot")
    parser.add_argument("--skip-decomposition", action="store_true")
    parser.add_argument(
        "--skip-center-of-mass",
        action="store_true",
        help="Keep source origins instead of recentering around collision volume.",
    )
    parser.add_argument(
        "--upload",
        metavar="GS_URL",
        help="Upload validated GLBs, for example gs://stackable-objects.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Print the Blender command without building or uploading.",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if not 0 < args.visual_decimate_ratio <= 1:
        raise ValueError("--visual-decimate-ratio must be within (0, 1]")
    source_root = Path(args.source_root).expanduser().resolve()
    output_directory = Path(args.output_directory).expanduser().resolve()
    work_directory = Path(args.work_directory).expanduser().resolve()
    blender = find_executable(
        args.blender,
        ["blender", "/Applications/Blender.app/Contents/MacOS/Blender"],
    )
    coacd = find_executable(args.coacd, ["coacd"])

    command = [
        blender,
        "--background",
        "--python",
        str(PROJECT_ROOT / "scripts" / "process_decomposed_meshes.py"),
        "--",
        "--visual-directory",
        str(source_root / "GLTF"),
        "--mesh-directory",
        str(source_root / "OBJ"),
        "--output-directory",
        str(output_directory),
        "--work-directory",
        str(work_directory),
        "--coacd",
        coacd,
        "--threshold",
        str(args.threshold),
        "--max-hulls",
        str(args.max_hulls),
        "--visual-decimate-ratio",
        str(args.visual_decimate_ratio),
        f"--output-suffix={args.output_suffix}",
    ]
    if args.names:
        command.extend(["--names", *args.names])
    if args.skip_decomposition:
        command.append("--skip-decomposition")
    if args.skip_center_of_mass:
        command.append("--skip-center-of-mass")

    if args.dry_run:
        print(" ".join(f'"{part}"' if " " in part else part for part in command))
        return 0

    subprocess.run(command, check=True)
    selected_names = {name.casefold() for name in args.names}
    assets = sorted(output_directory.glob("*.glb"))
    if selected_names:
        assets = [
            path
            for path in assets
            if (
                path.stem.casefold() in selected_names
                or (
                    args.output_suffix
                    and path.stem.casefold().endswith(args.output_suffix.casefold())
                    and path.stem[: -len(args.output_suffix)].casefold() in selected_names
                )
            )
        ]

    manifest = [validate_asset(path) for path in assets]
    manifest_name = "manifest.json"
    if args.output_suffix:
        manifest_name = f"manifest{args.output_suffix}.json"
    manifest_path = output_directory / manifest_name
    manifest_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    print(f"[validate] Wrote {manifest_path}")
    for asset in manifest:
        print(
            f"  {asset['file']}: {asset['visual_meshes']} visual meshes, "
            f"{asset['collision_hulls']} collision hulls"
        )

    mac_godot = sorted(Path("/Applications").glob("Godot*.app/Contents/MacOS/Godot"))
    godot = find_executable(args.godot, ["godot", *map(str, mac_godot)])
    subprocess.run(
        [
            godot,
            "--headless",
            "--path",
            str(PROJECT_ROOT),
            "--script",
            "res://scripts/validate_3d_assets.gd",
            "--",
            *[str(path) for path in assets],
        ],
        check=True,
    )

    if args.upload:
        gcloud = find_executable(None, ["gcloud"])
        destination = args.upload.rstrip("/") + "/"
        subprocess.run(
            [gcloud, "storage", "cp", *[str(path) for path in assets], destination],
            check=True,
        )
        subprocess.run([gcloud, "storage", "cp", str(manifest_path), destination], check=True)
        print(f"[upload] Uploaded {len(assets)} assets and manifest to {destination}")

    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (FileNotFoundError, subprocess.CalledProcessError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
