import argparse
import subprocess
import sys
from pathlib import Path

import bpy
from mathutils import Vector


COLLISION_SUFFIX = "-convcolonly"


def parse_args(argv: list[str]) -> argparse.Namespace:
    blender_args = argv[argv.index("--") + 1 :] if "--" in argv else []
    parser = argparse.ArgumentParser(
        description="Build GLBs containing visible meshes and CoACD collision hulls."
    )
    parser.add_argument("--visual-directory", required=True)
    parser.add_argument("--mesh-directory", required=True)
    parser.add_argument("--output-directory", required=True)
    parser.add_argument("--work-directory", required=True)
    parser.add_argument("--coacd", required=True)
    parser.add_argument("--threshold", type=float, default=0.05)
    parser.add_argument("--max-hulls", type=int, default=-1)
    parser.add_argument("--visual-decimate-ratio", type=float, default=1.0)
    parser.add_argument("--output-suffix", default="")
    parser.add_argument("--names", nargs="*", default=[])
    parser.add_argument("--skip-decomposition", action="store_true")
    parser.add_argument("--skip-center-of-mass", action="store_true")
    return parser.parse_args(blender_args)


def clear_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for collection in list(bpy.data.collections):
        if collection != bpy.context.scene.collection:
            bpy.data.collections.remove(collection)


def run_coacd(
    executable: Path,
    source_mesh: Path,
    output_mesh: Path,
    threshold: float,
    max_hulls: int,
) -> None:
    command = [
        str(executable),
        "-i",
        str(source_mesh),
        "-o",
        str(output_mesh),
        "-t",
        str(threshold),
        "--seed",
        "0",
    ]
    if max_hulls > 0:
        command.extend(["-c", str(max_hulls)])

    print(f"[decompose] {source_mesh.name}")
    subprocess.run(command, check=True)
    if not output_mesh.is_file():
        raise RuntimeError(f"CoACD did not create {output_mesh}")


def import_glb(path: Path) -> list[bpy.types.Object]:
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    return [
        obj
        for obj in bpy.data.objects
        if obj not in before and obj.type == "MESH"
    ]


def import_collision_parts(path: Path, asset_name: str) -> list[bpy.types.Object]:
    before = set(bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=str(path))
    imported = [
        obj
        for obj in bpy.data.objects
        if obj not in before and obj.type == "MESH"
    ]
    if not imported:
        raise RuntimeError(f"No collision meshes were imported from {path}")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in imported:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = imported[0]
    bpy.ops.object.join()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="LOOSE")
    bpy.ops.object.mode_set(mode="OBJECT")

    parts = sorted(
        [
            obj
            for obj in bpy.context.selected_objects
            if obj.type == "MESH"
        ],
        key=lambda obj: obj.name,
    )
    width = max(2, len(str(len(parts))))
    for index, obj in enumerate(parts, start=1):
        obj.name = f"{asset_name}_collision_{index:0{width}d}{COLLISION_SUFFIX}"
        obj.data.name = obj.name
    return parts


def decimate_visual_meshes(
    visual_meshes: list[bpy.types.Object],
    ratio: float,
) -> None:
    if ratio >= 1.0:
        return

    for obj in visual_meshes:
        modifier = obj.modifiers.new(name="StackEmDecimate", type="DECIMATE")
        modifier.ratio = ratio
        modifier.use_collapse_triangulate = True
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=modifier.name)


def mesh_volume_and_centroid(obj: bpy.types.Object) -> tuple[float, Vector]:
    evaluated = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
    mesh = evaluated.to_mesh()
    try:
        mesh.transform(obj.matrix_world)
        mesh.calc_loop_triangles()
        signed_volume = 0.0
        weighted_centroid = Vector()
        for triangle in mesh.loop_triangles:
            a, b, c = (mesh.vertices[index].co for index in triangle.vertices)
            tetra_volume = a.dot(b.cross(c)) / 6.0
            signed_volume += tetra_volume
            weighted_centroid += (a + b + c) * (tetra_volume / 4.0)
        if abs(signed_volume) < 1e-9:
            return 0.0, obj.matrix_world.translation.copy()
        return abs(signed_volume), weighted_centroid / signed_volume
    finally:
        evaluated.to_mesh_clear()


def recenter_on_volume_centroid(
    visual_meshes: list[bpy.types.Object],
    collision_parts: list[bpy.types.Object],
) -> tuple[Vector, float]:
    total_volume = 0.0
    weighted_center = Vector()
    for obj in collision_parts:
        volume, center = mesh_volume_and_centroid(obj)
        total_volume += volume
        weighted_center += center * volume
    center_of_mass = (
        weighted_center / total_volume
        if total_volume > 1e-9
        else Vector()
    )
    for obj in visual_meshes + collision_parts:
        world_matrix = obj.matrix_world.copy()
        world_matrix.translation -= center_of_mass
        obj.matrix_world = world_matrix
        obj["stackem_source_center_of_mass"] = list(center_of_mass)
        obj["stackem_volume_m3"] = total_volume
    return center_of_mass, total_volume


def export_combined_glb(
    visual_path: Path,
    collision_path: Path,
    output_path: Path,
    visual_decimate_ratio: float,
    recenter: bool,
) -> int:
    clear_scene()
    visual_meshes = import_glb(visual_path)
    if not visual_meshes:
        raise RuntimeError(f"No visible meshes were imported from {visual_path}")
    decimate_visual_meshes(visual_meshes, visual_decimate_ratio)

    collision_parts = import_collision_parts(collision_path, visual_path.stem)
    center_of_mass, volume = (
        recenter_on_volume_centroid(visual_meshes, collision_parts)
        if recenter
        else (Vector(), 0.0)
    )
    bpy.ops.object.select_all(action="DESELECT")
    for obj in visual_meshes + collision_parts:
        obj.select_set(True)

    output_path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(output_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
    )
    print(
        f"[export] {output_path.name}: "
        f"{len(visual_meshes)} visual meshes, {len(collision_parts)} collision hulls, "
        f"center={tuple(round(value, 5) for value in center_of_mass)}, "
        f"volume={volume:.5f} m3"
    )
    return len(collision_parts)


def main() -> int:
    args = parse_args(sys.argv)
    visual_directory = Path(args.visual_directory).resolve()
    mesh_directory = Path(args.mesh_directory).resolve()
    output_directory = Path(args.output_directory).resolve()
    work_directory = Path(args.work_directory).resolve()
    coacd = Path(args.coacd).resolve()
    if not 0 < args.visual_decimate_ratio <= 1:
        raise ValueError("--visual-decimate-ratio must be within (0, 1]")

    if not visual_directory.is_dir():
        raise ValueError(f"Visual directory does not exist: {visual_directory}")
    if not mesh_directory.is_dir():
        raise ValueError(f"Mesh directory does not exist: {mesh_directory}")
    if not coacd.is_file():
        raise ValueError(f"CoACD executable does not exist: {coacd}")

    output_directory.mkdir(parents=True, exist_ok=True)
    work_directory.mkdir(parents=True, exist_ok=True)
    requested_names = {name.casefold() for name in args.names}
    visual_files = sorted(visual_directory.glob("*.glb"))
    if requested_names:
        visual_files = [
            path for path in visual_files if path.stem.casefold() in requested_names
        ]
    if not visual_files:
        raise RuntimeError("No matching visual GLB files were found")

    failures: list[str] = []
    for visual_path in visual_files:
        source_mesh = mesh_directory / f"{visual_path.stem}.obj"
        collision_mesh = work_directory / f"{visual_path.stem}_coacd.obj"
        try:
            if not source_mesh.is_file():
                raise FileNotFoundError(f"Missing source OBJ: {source_mesh}")
            if not args.skip_decomposition or not collision_mesh.is_file():
                run_coacd(
                    coacd,
                    source_mesh,
                    collision_mesh,
                    args.threshold,
                    args.max_hulls,
                )
            export_combined_glb(
                visual_path,
                collision_mesh,
                output_directory / f"{visual_path.stem}{args.output_suffix}.glb",
                args.visual_decimate_ratio,
                not args.skip_center_of_mass,
            )
        except Exception as exc:
            failures.append(f"{visual_path.stem}: {exc}")
            print(f"[error] {failures[-1]}", file=sys.stderr)

    if failures:
        print("\nFailed assets:", file=sys.stderr)
        for failure in failures:
            print(f"  - {failure}", file=sys.stderr)
        return 1

    print(f"[done] Built {len(visual_files)} collision-ready assets")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
