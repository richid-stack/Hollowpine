# Roadmap

A grounded third-person action thriller, working title **Hollowpine**. We prove the basics are excellent
before building the campaign. Every milestone ends with pictures, a Windows build and the owner's approval.

| # | Milestone | Done when | State |
|---|---|---|---|
| 0 | Pipeline | GitHub builds the assets, tests the game, renders pictures and produces a Windows build | Done |
| 1 | Movement and camera | A realistic character walks, jogs, sprints and turns convincingly in a test yard | **In review** |
| 2 | One hand-to-hand fight | One encounter that feels heavy and dangerous: strikes, blocks, getting hit, stamina, one enemy who reacts | **In progress** (first version playable; see below) |
| 3 | Firearm | One weapon with believable handling, reloading, limited ammunition and enemy reactions | **In progress** (pistol, armour and gear playable; see below) |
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
- **Props.** Real photo-scanned models (CC0, from Poly Haven) stand in the yard: oil drums, Jersey barriers, tyres and rims, a fire
  hydrant, a rusty bin, a fuse cabinet, a generator, a tarp-covered car, crates, cement bags and more (see `docs/REALISM-PLAN.md`, section 15).
  The yard is a scene file (`game/scenes/yard_night.tscn`) that opens in the Godot editor.
- **Sound.** Harbour, night insects and a low town hum loop for as long as you are there; a ship's horn and a far dog
  sound now and then from a long way off; footsteps come from the feet. A man who is struck grunts, a heavy swing carries
  a breath, every swing rustles cloth, and a worn-out man (under 40% stamina) is heard breathing harder and quicker as it
  drops, the player and the enemy in different voices. All of it is cut from the private library by
  `hollowpine/make_area_sounds.py` and `hollowpine/make_body_sounds.py` in the private repository (silent in public builds).
- **Choosing the yard.** `HOLLOWPINE_AREA=night` or `dusk`. Pictures of the night yard:
  `HOLLOWPINE_ONLY=a1,a5 bash tools/preview.sh area` (shot names are in `Director._area_shots`). The build workflow
  publishes eight of them to the `ci-previews` branch.
- **Tests.** `game/tests/test_area.gd` (23 checks): the lane width and clear run, the gate to the lane is walkable,
  the camera is not inside a container, the opponent waits until you are close, footsteps happen only when moving,
  the beds play and loop, a pallet is stepped over, a stack of four pallets and a container are walls.
  `test_fight.gd` also checks that swings rustle, blows draw a grunt and a worn-out man breathes.

Still to do for this milestone: look at the real-texture pictures from the build and fix what is wrong, listen to
the sounds and adjust their levels, evidence to examine at the cleaned patch (milestone 6), weather (rain), more
variety in the windows and the props, and frame rate on a real graphics chip.


## Guns, armour and gear (7 December 2026, milestone 3)
The player starts with a 9 mm pistol in a hip holster, a belt, a torch and, in normal play, a vest, plates and a helmet.
It is the first version: the logic, the camera, the posing and the numbers are done and tested; the models are stand-ins.
- **Controls.** 1 draws or holsters the pistol. With it in hand, the right mouse button aims (the camera comes in over the
  shoulder, the mouse slows, the view narrows), the left mouse button fires, R reloads, T switches the torch on and off,
  F still kicks. Punches are off while a gun is in hand. Backspace starts the fight over at any time; R does it only
  once the fight is over. On a controller: D-pad up draws, left trigger aims, right trigger fires, X reloads, D-pad right is the torch.
- **The pistol.** Fifteen rounds in the magazine and 45 spare. A reload with a round still in the gun leaves one in the
  chamber (15 + 1); an empty gun takes longer and the slide is racked. A pull on an empty gun is a click; a second click reloads.
- **Shooting.** A bullet arrives at once at the spot under the crosshair, thrown a little off by chance: tight when you
  aim (0.3 degrees), loose from the hip (2.2), worse when you move and when you fire fast. Every shot kicks the camera
  up and sideways; half of the kick stays until you pull back. Damage depends on where it lands (head 3.4 times, neck 2.2,
  chest and belly 1, hips 0.9, legs 0.6, arms 0.45 of the base 20) and fades with distance from 30 m to half at 80 m. The
  bullet looks for the man's real body shapes (head, neck, chest, belly, hips, arms, legs), not one box. A bullet cannot
  be guarded against or dodged. A man who is hit staggers or falls through the same hit system as a punch.
- **Armour.** A vest, plates and a helmet each take a share of what lands on the zone they cover (vest 72%, plates 90% of
  a body shot; helmet 60% of a head shot; less against blows). They wear out: full effect above half their strength, then less, then none.
  Kit has weight and slows the run. Thin lines above the health bar show the armour that is left. A vest does nothing for the head.
- **Gear.** The holster and belt, magazine pouches and the torch. The torch rides on the gun's rail when the gun is up
  and is held out at the chest otherwise; it casts shadows except on the lowest graphics level.
- **Setting it up.** `HOLLOWPINE_LOADOUT=none|light|full|heavy|vest|armed` and `HOLLOWPINE_ENEMY_LOADOUT` choose what each
  man wears and carries (normal play: full for you, nothing for him). The numbers are in `game/data/weapons.json` and `game/data/gear.json`.
- **Look.** In the public build the gun is a box-built pistol and the vest and helmet are shapes fitted to the measured body.
- **Worn gear (15 December).** In the private build the real vest, plates and helmet are reshaped to the body and skinned to
  the skeleton (`tools/gear/skin_fit.py`), and a check fails the build if they sink into the body again (`tools/gear/gear_check.py`;
  vest 24% inside the body before, 0.5% at rest and 2.7% on average now, measured on the build's own character). The belt, a pistol-shaped holster and magazine pouches are built from the body and the real pistol (`tools/gear/belt_kit.py`). The holster still clips with the hand in the unarmed clips. See `docs/REALISM-PLAN.md` section 13.
  A private build swaps in real models (a Springfield XD pistol, a plate-carrier vest with plates and a tactical helmet; all
  CC BY, see `CREDITS.md`): `tools/gear/fit.py` scales and turns each one to the character's measured body and writes
  `res://assets/weapons/<name>.glb` and `res://assets/gear/<item>.glb`, and `GunModel` and `GearModel` use them when present.
  The hands are fitted to the gun's actual shape (`bash tools/fit_grip.sh`, see `docs/REALISM-PLAN.md` section 12): no skin goes into
  the pistol, the shooting hand's index finger rests on the trigger, the other hand wraps over it.
- **Sound.** Shot, draw, holster, magazine out and in, slide, dry click, casings, bullet impacts on concrete, metal, flesh and
  armour, a bullet passing close and the torch switch, cut from recordings in the private library by
  `hollowpine/make_gun_sounds.py` (silent in public builds).
- **Tests.** `game/tests/test_firearm.gd` (81 checks): the tables, the ray and body-shape geometry, holstered start, draw and
  holster, punches off with a gun in hand, accuracy, every body zone and its damage, a miss beside the shoulder, a hit on the
  ground (mark and sound), distance fall-off, ammunition and reloads, the dry click and automatic reload, a man put down by
  shots, vest, plates and helmet and their wear, kit weight slowing the run, an armed enemy shooting the player.
- **Pictures.** `HOLLOWPINE_ONLY=holster,gear,low,aim,fire,hit,reload,away GUN_STILL_SIZE=960x540 bash tools/preview.sh fightgun`
  (`gun_1_holstered`, `gun_1_gear_*`, `gun_8_heavy_*`, `gun_2_low_*`, `gun_3_aim_*`, `gun_4_fire_*`, `gun_5_hit_*`,
  `gun_6_reload_*`, `gun_7_holstering`). The build workflow publishes the gear, aim, fire, hit and reload ones.

Still to do for this milestone: the enemy does not use a gun yet (no ranged behaviour in his brain), real models for the
pistol, vest, plates and helmet, recorded hand and body movement for drawing, reloading and shooting (Mixamo pistol clips,
private builds only), listening to the gun sounds and adjusting their levels, a rifle or shotgun, taking cover, and frame rate on a real graphics chip.
