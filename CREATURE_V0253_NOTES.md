# v0.25.3 — Leg structures
Install over v0.25.2. No deletions.
Body > Leg structure: Classic (unchanged), Digitigrade (raised heel and tapered metatarsus), Unguligrade (raised heel and paired rounded hooves). Available for quadruped, biped, avian and dragon. Unguligrade overrides paw style. Old saves default to Classic. New seeded randomizations may choose a different structure and change previous seed results.
The new lower-leg sections share the existing knee pivot and preserve the IK endpoint. This is a geometric approximation, not a third articulated joint. Existing animation and export code is unchanged. Added smoke-test cases; Godot runtime not available here, so compile/render checks are outstanding.
