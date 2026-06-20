import argparse
import glob
import os
import subprocess
import sys

import bpy


def batch_process_vhacd(directory: str, vhacd_executable: str) -> None:
    if not os.path.isdir(directory):
        raise ValueError(f"{directory} is not a valid directory")

    if not os.path.isfile(vhacd_executable):
        raise ValueError(f"{vhacd_executable} is not a valid executable")

    obj_files = sorted(glob.glob(os.path.join(directory, "*.obj")))
    if not obj_files:
        print("No OBJ files found in the specified directory.")
        return

    print(f"Processing OBJ files in: {directory}")

    for obj_path in obj_files:
        obj_file = os.path.basename(obj_path)
        command = [vhacd_executable, obj_file]
        print(f"Running VHACD for: {obj_file}")

        try:
            result = subprocess.run(
                command,
                cwd=directory,
                check=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
        except subprocess.CalledProcessError as exc:
            print(f"Error processing {obj_file}:")
            print(exc.stderr)
            continue

        if result.stdout:
            print(result.stdout)
        if result.stderr:
            print(result.stderr)

        default_output = os.path.join(directory, "decomp.obj")
        if not os.path.exists(default_output):
            print(f"Expected output file not found for {obj_file}: {default_output}")
            continue

        base_name, _ = os.path.splitext(obj_file)
        renamed_output = os.path.join(directory, f"{base_name}_VHACD.obj")
        os.replace(default_output, renamed_output)
        print(f"Renamed decomp.obj -> {os.path.basename(renamed_output)}")


def process_vhacd_file(filepath: str, export_directory: str) -> None:
    print(f"Processing VHACD file: {filepath}")

    base_filename = os.path.splitext(os.path.basename(filepath))[0]
    collection_name = f"COL_{base_filename}"
    temp_collection = bpy.data.collections.new(collection_name)
    bpy.context.scene.collection.children.link(temp_collection)

    objects_before = set(bpy.data.objects)

    bpy.ops.wm.obj_import(filepath=filepath)

    imported_meshes = [
        obj for obj in bpy.data.objects
        if obj not in objects_before and obj.type == "MESH"
    ]
    if not imported_meshes:
        print(f"No mesh objects imported from {filepath}")
        bpy.data.collections.remove(temp_collection)
        return

    for obj in imported_meshes:
        for collection in list(obj.users_collection):
            collection.objects.unlink(obj)
        temp_collection.objects.link(obj)

    bpy.ops.object.select_all(action="DESELECT")
    for obj in temp_collection.objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = imported_meshes[0]

    bpy.ops.object.join()
    joined_obj = bpy.context.view_layer.objects.active
    print(f"Joined imported objects into: {joined_obj.name}")

    bpy.ops.object.origin_set(type="ORIGIN_CENTER_OF_MASS", center="MEDIAN")
    print("Set origin to center of mass.")

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="LOOSE")
    bpy.ops.object.mode_set(mode="OBJECT")
    print("Separated joined mesh by loose parts.")

    separated_meshes = [obj for obj in temp_collection.objects if obj.type == "MESH"]
    total_objects = len(separated_meshes)
    num_digits = len(str(total_objects))

    for index, obj in enumerate(sorted(separated_meshes, key=lambda item: item.name)):
        obj.name = f"{index:0{num_digits}d}-convcolonly"

    print("Renamed objects with Godot convex-collision suffix.")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in separated_meshes:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = separated_meshes[0]

    export_filepath = os.path.join(export_directory, f"{base_filename}.glb")
    bpy.ops.export_scene.gltf(
        filepath=export_filepath,
        export_format="GLB",
        use_selection=True,
    )
    print(f"Exported: {export_filepath}")

    for obj in list(temp_collection.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(temp_collection)
    print(f"Cleaned up temporary collection: {collection_name}")


def parse_args(argv: list[str]) -> argparse.Namespace:
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(
        description="Run VHACD on OBJ files and export Godot-friendly GLBs from Blender."
    )
    parser.add_argument("--directory", required=True, help="Directory containing OBJ files.")
    parser.add_argument("--vhacd", required=True, help="Path to the VHACD executable.")
    parser.add_argument(
        "--skip-vhacd",
        action="store_true",
        help="Skip the VHACD generation step and only process existing *_VHACD.obj files.",
    )
    return parser.parse_args(argv)


def main() -> int:
    args = parse_args(sys.argv)
    directory = os.path.abspath(args.directory)
    vhacd_executable = os.path.abspath(args.vhacd)

    if not args.skip_vhacd:
        batch_process_vhacd(directory, vhacd_executable)
        print("Done creating convex hulls from files.")

    vhacd_files = sorted(glob.glob(os.path.join(directory, "*_VHACD.obj")))
    if not vhacd_files:
        print("No VHACD output files found.")
        return 1

    for vhacd_filepath in vhacd_files:
        process_vhacd_file(vhacd_filepath, directory)

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
