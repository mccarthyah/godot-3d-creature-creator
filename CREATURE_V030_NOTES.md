# v0.30 development preview
Install over v0.26 preview. Changed/new files only; no deletions.

- v0.27: up to 12 custom torso attachments, optional mirrored pairs, angle/longitudinal placement, tilt, size, duplicate/remove. Raycasts against the largest original torso mesh; organic skin can shift relative to that source. Seven basic primitive styles. Uses accent color and follows the source's animation parent. Not a full surface gizmo or arbitrary limb attachment system.
- v0.28: seeded crossbreeding with selected named library creature of the same archetype. Blends numeric/color traits and chooses categorical traits; feature locks honored. Keeps current parent's construction, archetype and custom attachments. Save offspring under a new name. No persistent genealogy or evolution tree.
- v0.29: optional 16-direction sprite export (up to 256px); existing 8-direction up to 512px retained. Desktop output directory chooser remembers last folder. Same PNG, JSON, SpriteFrames and scene format. No batch, LOD, normal maps, atlas baking or event editor yet. 16-direction rendering doubles model count and can be expensive.
- v0.30: 40-step design undo/redo at rebuild boundaries, full preview toggle, background color, manual recovery snapshot. Does not track camera, seed, library operations or animation selection. No automatic recovery, timeline, favorites or thumbnails yet.

Validation: ZIP integrity and independent sheet layout arithmetic checked. Godot executable unavailable; compilation, graphical appearance, attachment placement and actual exports not verified. Run `godot --headless --path . --script tests/studio_v030_test.gd` after import. Commit your working project before installing.
