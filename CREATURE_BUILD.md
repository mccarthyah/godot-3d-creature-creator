# Creature Studio — prototype 0.1

Based on d3805a1. The default scene is now scenes/creature_studio.tscn. The original humanoid editor remains intact at scenes/main.tscn (open and run with F6).

New files: scripts/creature/definition.gd, quadruped.gd, studio.gd and scenes/creature_studio.tscn. The quadruped uses the existing MeshFactory for spheres and tapered sweeps. It provides six style selectors, four proportion sliders, four colors, deterministic seeded generation, orbit/zoom and five procedural animation previews. Styles are parameter variations, not individually sculpted assets. Geometry overlaps rather than using a continuous skinned surface. Bite is a head motion placeholder. No creature sprite export, persistence, or other archetypes yet; original humanoid export remains available in the original scene.

Runtime verification required: open project in Godot, press F5, exercise every selector, slider, color, animation and seed button; orbit and zoom. F6 on original main scene checks preservation. Godot executable was unavailable in build environment; no runtime or parser verification claimed.

## v0.2
Five quadruped presets, swept torso and ears, articulated knees, dorsal features, and one local JSON save slot. Existing humanoid tools remain unchanged. Runtime verification required; no Godot executable available. The torso is a continuous sweep, not a fully skinned or fused creature mesh.
