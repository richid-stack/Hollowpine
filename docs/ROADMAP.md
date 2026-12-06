# Roadmap

A grounded third-person action thriller, working title **Hollowpine**. We prove the basics are excellent
before building the campaign. Every milestone ends with pictures, a Windows build and the owner's approval.

| # | Milestone | Done when | State |
|---|---|---|---|
| 0 | Pipeline | GitHub builds the assets, tests the game, renders pictures and produces a Windows build | Done |
| 1 | Movement and camera | A realistic character walks, jogs, sprints and turns convincingly in a test yard | **In review** |
| 2 | One hand-to-hand fight | One encounter that feels heavy and dangerous: strikes, blocks, getting hit, stamina, one enemy who reacts | **In progress** (first version playable; see below) |
| 3 | Firearm | One weapon with believable handling, reloading, limited ammunition and enemy reactions | |
| 4 | One detailed urban area | A street or compound at final quality, with sound | **In progress** (night yard first version; see below) |
| 5 | Enemy behaviour | Enemies communicate, take cover, flank, search and retreat | |
| 6 | Investigation | Examine a scene, collect evidence, connect facts, be able to be wrong | |
| 7 | Vertical slice | One chapter, start to finish, at the quality of the whole game | |
| 8 | Campaign and release | Remaining chapters, voices, music, accessibility, performance, testing | |

## Direction for the fight (owner, 2 December 2026)
Brutal, grounded, cinematic close-quarters combat with explosive bursts of violence. It must feel like real life.
In plain words, that means:
- **Short and decisive.** A few clean hits end a fight, for the player as well as the enemy. Stamina, injury and
  mistakes matter. No health-bar sponges.
- **Real weight.** A tiny freeze on impact, a camera knock, layered recorded impact sounds, and enemies that
  stagger, stumble and fall under physics instead of playing one canned fall.
- **Real movement.** Motion-captured fighting from performers (including two-person fight captures), blended
  with the walking and running we already have, with feet kept planted on the ground.
- **A camera that fights with you.** Tighter and lower in close combat, with short cinematic angles on finishing
  moves.
- **Real sound.** Recorded impacts, breath, cloth and footsteps; no sound is invented by a synthesiser.

## Before milestone 2
- The owner agrees the direction of the fight.
- Combat animation source: the public build uses CMU motion capture (stiff "shadow boxing", no hit-reaction clips).
  Private builds can cut the moves from Mixamo clips instead (`MIXAMO_DIR=<folder> bash tools/build_assets.sh`):
  a real boxer's guard, a hook and a cross that land, recorded hit reactions for head and body, a knockdown and
  getting up. The raw Mixamo files must never be in the public repository, so those builds are made from the
  owner's private repository. Still to do from the Mixamo set: blocks and dodges, a clean jab, a second enemy.
  The Rokoko free mocap pack was looked at too (5 Dec 2026, any move can be viewed with
  `HOLLOWPINE_CLIPS=<move names> HOLLOWPINE_ONLY=clipsonly bash tools/preview.sh fightstills`): its fights are staged
  or stylised (reality-TV scuffles, a jumping spin kick, a tumbling knockout), so the fighting stays on Mixamo.
  Keep the pack for the movement and gun clips.
- Before building on a pack, check how it looks and moves by opening it on GitHub (`probe-pack` workflow).
- The repository is public and its Releases contain Mixamo files, so decide first: make the repository private, or
  remove those files from the public Release. See "The Hollowpine release" in `docs/TOOLS.md`.

## Known improvements to movement
- Feet slide a little (about 0.24 m/s walking and jogging, 0.45 sprinting): add foot locking.
- Footstep sounds play whenever a foot lands (found from where the ankle bone is, so every stride has one); the recordings are only in private builds.
- Low edges (a pallet, a kerb, up to 30 cm) are stepped onto instead of stopping the body like a wall; taller things stay walls (`Fighter._step_up`, tested in `test_area.gd`). The body is lifted in one tick and the camera smooths it; there is no climbing animation yet.
- Only one take per movement: add starts, stops and turns on the spot.
- Frame rate has not been measured on real hardware.

## Where the fight stands (3 December 2026)
Works and is tested (54 automated checks): five strikes that hit where the fist or foot really is, a three-punch
combination, guard with a short parry window, guard break, dodge with a moment of safety, stamina, stagger, shove,
knockdown with slow motion, and an opponent who walks up, circles, guards, dodges and throws combinations.
Sound is chosen for every swing, blow, block and fall (from the owner's private library; silent without it).

Known to be rough, in the order they will be worked on:
- The body movement is cut from the CMU motion-capture library and looks like shadow boxing: long stepping
  strides, feet slide during dodges and sideways steps, no clips for being hit (the body only springs back).
- Both men are the same body and face, the enemy only wears other colours. A second model is needed.
- Breathing, grunts and cloth now exist (see Sound under the area), but the voices are few and borrowed (one man's breathing for the player, another's for the enemy; eight grunts shared by both); the knockdown is one fixed clip, not a ragdoll.
- Sounds were picked by file name and loudness, not by ear. They need listening to and adjusting.

## The night yard (5 December 2026, milestone 4)
The first area is chapter 1: a container yard at night in Port Meridian. It is the default for normal play. The older
open yard at dusk is kept for the tests, the tours and the recorded fight video.
- **Layout.** You start at the gate. A floodlit mast stands in front of a 3.4 m lane between stacked containers, with
  a hut, a cleaned patch of ground under police tape, drums, a barrier and clutter. A man waits in the dark at the
  far end of the lane and starts walking when you come within 11 m (an ambush).
- **Look.** A sky made from maths (stars, a moon and halo, cloud lit orange from below by the town), a moon light, thick
  haze so that the floodlights show their beams, a cool light that rides on each fighter so they never go black, and
  lit and dark windows in the skyline.
- **Sound.** Harbour, night insects and a low town hum loop for as long as you are there; a ship's horn and a far dog
  sound now and then from a long way off; footsteps come from the feet. A man who is struck grunts, a heavy swing carries
  a breath, every swing rustles cloth, and a worn-out man (under 40% stamina) is heard breathing harder and quicker as it
  drops, the player and the enemy in different voices. All of it is cut from the private library by
  `hollowpine/make_area_sounds.py` and `hollowpine/make_body_sounds.py` in the private repository (silent in public builds).
- **Choosing the yard.** `HOLLOWPINE_AREA=night` or `dusk`. Pictures of the night yard:
  `HOLLOWPINE_ONLY=a1,a5 bash tools/preview.sh area` (shot names are in `Director._area_shots`). The build workflow
  publishes four of them to the `ci-previews` branch.
- **Tests.** `game/tests/test_area.gd` (23 checks): the lane width and clear run, the gate to the lane is walkable,
  the camera is not inside a container, the opponent waits until you are close, footsteps happen only when moving,
  the beds play and loop, a pallet is stepped over, a stack of four pallets and a container are walls.
  `test_fight.gd` also checks that swings rustle, blows draw a grunt and a worn-out man breathes.

Still to do for this milestone: look at the real-texture pictures from the build and fix what is wrong, listen to
the sounds and adjust their levels, evidence to examine at the cleaned patch (milestone 6), weather (rain), more
variety in the windows and the props, and frame rate on a real graphics chip.
