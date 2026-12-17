# v0.25.1 animation refinement
Apply over v0.25 preview. No deletions.
- Restore authored transforms before each pose evaluation, including export sampling; prevents unkeyed transforms from persisting across actions.
- Planar IK uses separate stance and swing phases, with constant-speed backward stance travel and smooth lifted recovery. Idle and Land use rest foot targets. Dragon diagonal phase offsets corrected.
- Adds Sprint, Land, Tail Whip, Headbutt, Threaten, Glide and Sniff, filtered in the studio. Behaviour export group added; Pounce classified as combat.
- Idle and Walk remain the only looping clips. All new clips return to the previous base animation.
- Extended smoke test includes out-of-order sampling and return-to-Walk checks.
Limitations: no Godot executable available; tests are supplied but not executed. IK is planar and relative to rest foot centers, not terrain collision or world-space root motion. Extreme proportions can exceed reach. Visual tuning, complete facial/limb customization and remaining roadmap clips are still pending.
