---
name: combat-weight-and-contact
description: Use for Hollowpine hand-to-hand combat and body movement: strikes, hit reactions, stagger, knockdown, footsteps and foot sliding, weight, balance, camera impact.
---
# Combat weight and contact (Hollowpine)

Owner's direction: brutal, grounded, cinematic close quarters; feels like real life (`docs/ROADMAP.md`, "Direction for the fight").

## Where it lives
`game/scripts/fighter.gd` (moves table, hit windows, push, stun, steps, step-up), `reaction.gd`, `brain.gd`, `encounter.gd`,
`camera_rig.gd`, `fight_audio.gd`. Tests: `game/tests/test_fight.gd`, `test_movement.gd`.

## What gives weight, in order
1. Anticipation and follow-through in the motion itself (motion capture, not invented curves).
2. Contact only when fist or foot really reaches the body inside the hit window.
3. Short freeze, push along the blow, head and spine flinch, camera knock, layered recorded sound, all on the same frame.
4. The victim loses balance and takes a recovery step before acting again.
5. Planted feet stay planted. Known fault: feet slide about 0.24 m/s walking and jogging, 0.45 sprinting; foot locking is still missing.

## Sources and limits
Public builds use CMU motion capture (stiff). Private builds cut moves from Mixamo; raw Mixamo files never enter the public repo.
Few clean hits end a fight: do not turn health into a sponge to make fights longer.

## Verify
Run `bash tools/test.sh`; render `bash tools/preview.sh fight` or `fightstills`; judge a sequence of frames, not one pose.
