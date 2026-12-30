---
name: visual-verification-loop
description: Use after any visual change in Hollowpine (models, materials, lights, poses, animation, UI, scenes) and before telling the owner it looks right.
---
# Look before claiming

1. `godot --headless --path game --check-only --script res://<edited script>` before a long render.
2. `godot --headless --path game --import` after new or changed assets or a new `class_name`.
3. Render: `bash tools/preview.sh stills|area|fightstills|fightgun`; `HOLLOWPINE_ONLY=<name>` for one picture.
   Props: `game/tools/prop_sheet.gd`.
4. Open the picture and look. Compare with the previous one. Characters and contact need several angles.
5. State what was not checked. Software rendering shows appearance only, never speed; frame rate needs the owner's PC.
6. Local pictures may use stand-in ground textures; CI pictures on the `ci-previews` branch show the real ones.

Look for: floating or sinking objects, missing contact shadows, clipping, flat silhouettes, repeated tiles, wrong scale, too dark to read.
