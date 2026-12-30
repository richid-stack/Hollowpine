---
name: weapon-character-interaction
description: Use for anything where a Hollowpine character touches a weapon or worn kit: grip, hand IK, aiming, recoil, reload, draw and holster, weapon switching, fingers or hands clipping through a gun or gear.
---
# Weapon and character interaction (Hollowpine)

## Where it lives
- `game/scripts/aim_pose.gd` (`SkeletonModifier3D`, runs last): places the gun, turns the spine, two-bone arm IK to the grips, kick.
- `game/scripts/firearm.gd` (state and ballistics), `fist_pose.gd` (finger bends), `grip.gd` (reads the fitted grip).
- `game/tools/grip_fit.gd` + `grip_solid.gd`, run by `bash tools/fit_grip.sh [stand-in]`: fits hands to the gun's real triangles.
- Gear: `tools/gear/{fit,skin_fit,belt_kit,gear_probe,gear_check}.py`. Numbers: `game/data/weapons.json`, `gear.json`.
- History and measurements: `docs/REALISM-PLAN.md` sections 12 and 13. Read them before changing anything.

## Rules
1. Measure contact against the gun's surface and the character's real skin, never by eye alone. Test fails above 3 mm of skin inside the gun.
2. A new or changed gun model means refitting the grip, then re-running `test_firearm.gd`.
3. Trigger finger on the trigger, support hand wraps over the shooting hand, no finger inside metal.
4. Recorded motion first; calculated pose only for what no clip covers. Do not hand-invent a reload or draw if a licensed clip exists.
5. Fit and check against the full character the online build makes (jacket and trousers included); a stale local body gave wrong numbers before.
6. Transitions blend: no one-frame snap or teleport of gun or hands. Check the frames between states, not only the end poses.

## Open problems
Holster clips the hand in unarmed clips; reload hand goes to the recorded magazine place; support thumb lies on the slide side;
support wrist twist and recoil not yet judged in motion; the enemy does not use a gun.

## Before saying it is done
Run `bash tools/test.sh`, render `bash tools/preview.sh fightgun`, look from front, both sides and above (see `visual-verification-loop`).
Say what only the owner can judge: feel in motion.
