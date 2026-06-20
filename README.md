# stack'em

Godot prototype for a 3D stacking game using downloadable animal assets and custom convex collision decomposition.

## Current project status

- GitHub remote: [arjuna-dev/stackem](https://github.com/arjuna-dev/stackem)
- Current asset flow is implemented in [main.gd](/Users/alejandrocamus/Documents/dev/stack'em/stack'em/main.gd).
- The current local asset list is defined in [utils/available_objects.gd](/Users/alejandrocamus/Documents/dev/stack'em/stack'em/utils/available_objects.gd).
- The repo contains local collision-generation experiments in [../collision-experiments](/Users/alejandrocamus/Documents/dev/stack'em/collision-experiments).

## Running

Android install and debug shortcuts are also listed in [cheatsheet.md](/Users/alejandrocamus/Documents/dev/stack'em/stack'em/cheatsheet.md).

```bash
adb install "stack'em.apk"
adb logcat -s godot
```

## 3D collision workflow we recovered

We ran into a problem with Godot's default multiple-convex-shapes generation: it was fast enough, but the generated convex hulls were too thick and inaccurate for a stacking game.

The workaround we used was:

1. Run convex decomposition outside Godot.
2. Import the decomposed result into Blender.
3. Rename the generated parts so Godot recognizes them as convex collision nodes.
4. Set the origin to the center of mass.
5. Export as a Godot-friendly `.glb`.

This workflow was recovered from the Reddit thread:

- [How to create multiple convex shapes that are a bit better than godot's default?](https://www.reddit.com/r/godot/comments/1inahx2/how_to_create_multiple_convex_shapes_that_are_a/)

The decomposition tools mentioned there were:

- [V-HACD](https://github.com/kmammou/v-hacd)
- [CoACD](https://github.com/SarahWeiii/CoACD)

## Repo evidence related to that workflow

- [Horse-coacd.glb](/Users/alejandrocamus/Documents/dev/stack'em/stack'em/Horse-coacd.glb)
- [Horse.tscn](/Users/alejandrocamus/Documents/dev/stack'em/stack'em/Horse.tscn)
- [main.tscn](/Users/alejandrocamus/Documents/dev/stack'em/stack'em/main.tscn)
- [../collision-experiments](/Users/alejandrocamus/Documents/dev/stack'em/collision-experiments)

The current local uncommitted collision experiment in `main.tscn` contains a large set of `ConvexPolygonShape3D` pieces under a `RigidBody3D`, which matches the recovered workflow above.

## Included automation script

We vendored a cleaned-up version of the Blender script originally referenced here:

- [arjuna-dev/blender-batch-process-decomposed-images-for-godot](https://github.com/arjuna-dev/blender-batch-process-decomposed-images-for-godot/blob/main/main.py)

Local copy:

- [scripts/process_decomposed_meshes.py](/Users/alejandrocamus/Documents/dev/stack'em/stack'em/scripts/process_decomposed_meshes.py)

What it does:

- runs VHACD on every `.obj` in a directory
- renames `decomp.obj` outputs to `<name>_VHACD.obj`
- imports each result into Blender
- joins pieces, sets origin to center of mass, separates by loose parts
- renames the parts using Godot's `-convcolonly` suffix
- exports a `.glb` ready for Godot import

### Example CLI usage

You can run the Blender automation headlessly from the command line:

```bash
blender -b -P scripts/process_decomposed_meshes.py -- \
  --directory "/path/to/obj/files" \
  --vhacd "/usr/local/bin/vhacd"
```

This is preferable to doing the renaming manually in Blender because it is scriptable and repeatable.

## Automation follow-up idea

We should consider pushing this even further toward a CLI-first workflow.

Two promising options:

1. Keep Blender in the pipeline, but only in headless mode.
   This is the safest next step because the Godot-specific renaming and center-of-mass steps are already expressible in Blender's Python API.

2. Replace Blender for the renaming/export step with pure CLI tooling if we can find a reliable path.
   This would likely require a toolchain that can:
   - import decomposed OBJ parts
   - set object origins or transforms deterministically
   - rename mesh nodes to Godot-compatible names
   - export a `.glb` scene preserving those node names

For now, option 1 is the practical automation path. If we revisit this later, the first thing to test is whether `assimp`, `gltf-transform`, or another GLTF/scene CLI can preserve the exact naming/layout Godot expects without needing Blender at all.
