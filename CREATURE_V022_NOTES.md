# Creature Creator v0.22 — organic anatomy
Incremental update for v0.20.14 (after the v0.20.13 tusk seating update).
Extract into the existing project directory, preserving paths, and overwrite the matching files. New scripts are included. No assets or texture imports need replacing.

## What's new
- **Body > Body construction:** Classic (modular), Organic (default for new creatures), Sculpted (firmer transitions and fuller muscle shapes). Older saved designs default to Classic so the change does not silently alter them.
- **Body > Organic shaping:** expandable section with body blend, muscularity, joint fullness, waist fullness, neck fullness, tail root and paw fullness. Only relevant controls are shown. Try the same seed with each construction mode.
- Continuous implicit-surface mesh generation for the soft anatomical parts of all ten archetypes. Shoulders, hips, necks, limbs, feet, ears, tail roots and compatible muzzles blend where appropriate. Existing animation drivers now drive a four-weight skinned mesh. Subtle idle breathing on organic models.
- Region-specific material groups share surface normals and bone weights; colour transitions, scale relief, chitin relief and shell fur are retained. Hard horns, claws, hooves, teeth, tusks, beaks, feathers and wing membranes stay separate. Fanged/tusked muzzles and articulated jaws remain modular for clearance.
- The v0.20.8.1 varied elemental geometry and Effects controls are restored; these were absent from the later full baseline. Previous touch seed controls and the v0.20.14 sprite export workflow remain.
- Animated skeleton and skin bindings are included in GLB export; sprite framing uses conservative animated bounds.

## Verification
- Godot 4.8 headless project launch and existing creature pose/recovery test.
- New tests/organic_anatomy_test.gd exercises all 10 archetypes, valid and normalized bone weights, pose sampling, Classic/Sculpted modes, legacy save migration, anatomy persistence, all 10 non-neutral elemental effects, regional materials and skinned shell-fur bindings.
- GLB was exported with Idle, Walk and Bite, then reimported and tested for skeleton, skinned mesh, animation player and joint tracks.
- A CPU-rasterized comparison of the generated Classic and Organic quadruped meshes was inspected for geometry and shading (not a Godot renderer screenshot).
- Run locally: `godot --headless --path . --script tests/organic_anatomy_test.gd`

## Limitations
- Godot's graphical renderer was unavailable here, and the installed test engine is 4.8 rather than 4.7.2. Validate appearance, shader output and actual sprite renders on your machine. The GLB round-trip is tested headlessly; full PBR texture, shader fur and elemental effect baking into portable GLB files is not introduced by this update.
- Organic is an approximate implicit surface with linear blend skinning, not a full anatomical muscle simulation or automatic quad retopology. Very extreme sliders or combinations can still need adjustment. Some voxel-resolution shading is possible.
- First-time builds took roughly 0.7–2.5 seconds in the test environment; geometry is cached for repeat renders and slider updates are debounced.
