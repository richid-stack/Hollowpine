# Realism plan: what we found (11–12 December 2026)

Written after the owner said the game looks stiff and "below the belt", and asked for everything to be checked
and put down before any more building. **Nothing in this file has been built yet.** The owner gives the go-ahead.

Labels: **Checked** = I ran it or read the source myself. **Not checked** = believed, needs a test first.

## 1. Honest verdict
- The mechanics work (strikes, guard, dodge, stamina, gun, reload, armour, 28/69/23/68 automated checks pass).
- The look and the feel are a technical prototype, not a good game yet. People look like mannequins, the gun hold is
  a calculated pose, the enemy has no gun behaviour, and the public build uses box stand-ins for gear.
- I cannot judge feel (timing, weight, how a hit "lands") from still pictures. The owner's eyes and hands are the
  real test, so we need the owner's 20-second screen recordings (Win+Alt+R in Windows) as the feel check.

## 2. Why it looks stiff (the real causes)
1. **The gun hold, the fist pose and the hit reactions are calculated by code** (`aim_pose.gd`, `FistPose`,
   `Reaction`), not recorded or hand-animated. Code poses have no weight shifts, no breathing, no overlap.
2. **The whole game is built by code.** `main.tscn` holds one empty node; `main.gd` builds everything. Nothing can
   be opened and edited in the Godot editor, so nobody (not even the owner later) can tune it by eye.
3. **Real gun clips were available and never used.** `docs/TOOLS.md` (3 Dec) and `docs/ROADMAP.md` (5 Dec) already
   said to use Quaternius and Rokoko clips for guns. I built a calculated pose instead. That was the wrong call.
4. **The review loop was too slow**: 1–4 minutes per Godot picture, so I looked at too little. Fixed below.
5. Not the main cause: "Claude can't see the screen". I can look at still pictures; what I cannot do is watch
   continuous video or feel timing.

## 3. Seeing the real tools (Checked)
| Way to look | Result | Speed |
|---|---|---|
| Blender clip sheet (`tools/view/clipsheet.py`) | Any animation on the real character, 8 frames in a row | about 4 s |
| Stick-figure sheet (`tools/view/sticksheet.py`) | Any FBX or GLB skeleton, front and side, no mesh needed | a few s |
| Godot editor on a virtual screen in the workspace | Opens, screenshot works. Shows one empty "Main" scene | about 75 s to start |
| **Real Blender 5.3.1 window on a free GitHub machine** (`viewstation.yml`, branch `ci-view`) | **Works.** Whole window seen (menus, outliner, properties, timeline) and driven with key presses (switched to the Sculpting workspace). Run 48855163189, 2 min 16 s, free (public repo) | about 2 min per round |
| Interactive relay (not built) | A long job on the free public machine that polls a branch for commands and pushes screenshots back; would give about 10–20 s per round and a real Blender/Godot window to work in | needs trust controls (only the owner's commits run) |
| Continuous video | Not possible. I only receive still pictures | – |
| Computer control / browser control / scheduled tasks | **Not included in the owner's free Claude plan**; no setting turns them on. A paid plan would | – |
| Codespaces | I cannot join one (no inbound access to the cloud workspace; network is allowlisted). It would also use the same billing. Not useful for me | – |

Software rendering shows how things *look*, never how fast they run. Frame rate only from the owner's PC.

## 4. Animation sources found (all Checked by listing and by pictures unless noted)
| Source | Licence | Useful clips | Notes |
|---|---|---|---|
| **Quaternius Universal Animation Library 1 and 2** (`UAL1.glb`, 65-bone mannequin skeleton, Godot-ready) | CC0, Ship | `Pistol_Idle_Loop` (40 f), `Pistol_Shoot` (15), `Pistol_Reload` (40), `Pistol_Aim_Neutral/Up/Down` (aim poses), Idle/Walk/Jog/Sprint (+ Crouch, Crawl), Hit_Chest/Head/Shoulder/Stomach/Knockback, Death01/02, Dodge, Roll, Melee and Punch sets | No pistol walk, run, draw or holster. Two-hand pistol hold and real reload confirmed by picture. Needs retargeting onto our skeleton (Not checked) |
| **ZenXChaos / Montray Davis shooter sets** (40 FBX) | Unlicense, Ship | Revolver aim idle, shoot, walk, turn, crouch-aim idle/walk, reload (start/loop/end), search ammo; shotgun aim idle/walk; shooter locomotion; deaths and hit-deaths | Different skeleton (`L_Ankle` names), needs retargeting |
| **Rokoko free mocap** (769 MB, `Guns/`, `Pistol_01/02`, `Pistol_BehindCover`, `DrinkingCoffee_PullingGun` = a draw) | Rokoko free licence: commercial use in games allowed; **redistribution not stated**, so private builds only until read in full | Pistol light/medium/heavy, behind-cover crouch and peek, a draw | Long acted takes (up to 1,600 frames, start in T-pose); must be cut into short clips; quality moderate |
| Mixamo rifle and gun clips in the public `Annimate` release | Mixamo terms: use in games allowed, **raw files may not be redistributed** | Firing rifle, aiming idle, cover | The raw files must come out of the public release (owner already asked) |
| Mixamo "Guns" pack and ERJA `MotionLibrary_Weapons` | Guns: Mixamo terms; ERJA: no licence file, so private only | Pistol light/medium/heavy, gun fu, rifle, shotgun | Private use only until a licence is found |
| Private Game-Asset Mixamo set (293 clips) | Mixamo terms, private only | Fists, swords, hits, deaths, injured movement | **No pistol or rifle clips in it** |

Recommended gun set (first pass): Quaternius `Pistol_Idle/Aim/Shoot/Reload` + a standing draw cut from Rokoko
(private builds) + Quaternius hits/deaths for the armed enemy. Everything CC0 can also go into the public build.

## 5. What Godot 4.7.2 gives us (Checked: asked the engine itself which classes exist)
Present: `AnimationTree` (BlendSpace2D, StateMachine, BlendTree, OneShot, TimeScale), `RetargetModifier3D` and
`BoneMap`, `TwoBoneIK3D` (hands on the gun, feet on the ground), `LookAtModifier3D` (head and eyes follow),
`AimModifier3D`, `SpringBoneSimulator3D` (straps, hair, cloth ends), `PhysicalBoneSimulator3D` (ragdoll, partial
ragdoll), `SoftBody3D`, `VoxelGI`, `LightmapGI`, `ReflectionProbe`, `FogVolume`, `Decal` (bullet holes),
`GPUParticles3D` (muzzle flash, dust, sparks), `CameraAttributesPhysical`, `Compositor` effects, `OccluderInstance3D`.
Not present: Cloth3D, a motion-matching system. (SDFGI, SSR, SSIL and volumetric fog are engine settings; Not
checked which of them the game already turns on.)

## 6. Restructure into real Godot scenes (agreed direction)
Today: one empty scene and ~1,100 lines of code that build a fighter. Target:
- `fighter.tscn`: skeleton + mesh + `AnimationTree` + IK and look-at modifiers + marker points, all visible and
  editable in the Godot editor.
- `pistol.tscn`: the real pistol with `Marker3D` for grip (right and left hand) and muzzle.
- `camera_rig.tscn`, `hud.tscn`, `encounter.tscn`, `yard.tscn` as separate scenes.
- Code keeps only the *rules* (hit detection, stamina, AI); it stops drawing poses.
- Animation comes from recorded clips (section 4), blended by the `AnimationTree`; code adds only the small things
  clips cannot: hands snapped to the grip (`TwoBoneIK3D`), feet on the ground, head look-at, breathing, weight
  shift, camera and hit-stop feel.
- The generated assets (`tools/build_assets.sh`) stay; they now produce files a scene loads, not nodes code assembles.

## 7. Building without the private repo's credit (Checked from GitHub's pricing page, copy dated 8 Dec)
- Free plan gets a monthly **dollar** allowance ($12) on **private** repos (Windows 2-core is $0.010/min,
  Linux 2-core $0.006/min). Once used up, builds are blocked until the next month or a payment method is added.
- **Public repos on standard machines are free** and do not use the allowance (public: 4 CPUs, 16 GB; private:
  2 CPUs, 8 GB). GPU machines need a paid Team/Enterprise plan. Longest job is normally 6 hours (Not checked).
- Plan: build in the public Hollowpine repo, then push the finished private build straight into the private
  Game-Asset repo. **Needs a token from the owner** (fine-grained, only the Game-Asset repository, Contents
  read and write, 90-day expiry), saved in the Hollowpine repo's Settings > Secrets as `GAME_ASSET_TOKEN`.
  **The owner never pastes it into chat.** I will not create any token.
- Safety rules for that plan (the repo is public, so logs and artifacts are public):
  1. Never `upload-artifact` or release anything made from private files; push only to the private repo.
  2. Never print private file names, sizes or contents in the log; mask the token.
  3. Run the private job only for the owner's own pushes; pull requests from forks get no secrets.
  4. The public build and the private build stay two separate jobs with two separate outputs.
  5. Do not change `private-game-build.yml` in Game-Asset (another game's); only `hollowpine-private-build.yml`.
- Other ways to build: self-hosted runner on the owner's PC (free, real fps, but it runs code on the owner's
  computer, so owner-only triggers are essential); Kaggle free GPU (not reachable from my workspace); a local build
  in my workspace delivered via the `local-builds` branch (works today; build 2 is made and not yet delivered).

## 8. REA (`richid-stack/rea`, Checked)
- Runs headless. `rea inspect-artifact build/win/Hollowpine.exe` took 6.8 s: Godot 4.7.2 package, 658 files, all
  658 hashes verified. It did not open scenes or scripts inside the package.
- Good for: **auditing our own builds** (prove the public build has no private files, as a CI check), inspecting
  an add-on or pack before using it, checking websites and tools.
- Not a way to learn "how popular games feel": feel is in motion, not in files. Commercial games' files are
  usually packed or encrypted, and pulling assets or animation out of them is "ripped from other games" (**Never**
  in `CLAUDE.md`) and probably breaks their licence. To study good games, use open-source games' source code, making-of
  talks, and the owner's own recordings instead.
- I did not run `rea setup` (it edits agent configuration). Needs the owner's approval first.

## 9. Order of work after the go-ahead
1. Put the Quaternius pistol clips on our character and review them with the clip sheet (in a few seconds) next to
   the real pistol. Fix retargeting here before touching the game.
2. Restructure into real scenes (section 6), tests stay green after every step.
3. Replace the calculated gun pose with the clips in the `AnimationTree`; add `TwoBoneIK3D` hand lock, foot IK,
   head look-at, breathing and weight shift; armed enemy with the same clips.
4. Hit reactions, ragdoll blend, camera and hit-stop feel.
5. Lighting pass (probes, fog, decals), then gun feel (flash, shell, recoil clips).
6. After each step: picture sheets (and a short video) for the owner. The owner downloads only when it looks right,
   and sends a 20-second recording of the real feel.

## 10. Decisions needed from the owner
1. Go-ahead for sections 6 and 9.
2. Build route: token and public-then-private (section 7) now, or keep local builds delivered through
   `local-builds` until the token is ready.
3. Remove the Mixamo and weapon raw files from the public `Annimate` and `weapons` releases (still there).
4. Whether I may run REA's `setup` (default: no) and add a CI check that the public build holds no private files.
5. Whether to build the interactive relay for real Blender/Godot windows (free, needs the owner-only trust rule).

## 11. Status, 12 December (what is done, what is not)
Done and checked:
- Step 1 of section 9. The recorded Quaternius pistol clips (CC0) are retargeted onto our character by
  `tools/character/ual_clips.py` and stored in `hero.glb` (hold, aim up, aim down, shoot, reload).
- Step 3, gun part. The animation tree has a gun layer (`Fighter._add_gun_layer`): an aim-down / level / aim-up line,
  an upper-body blend (walk with the gun up), a full-body blend (stand with the gun up) and the recorded reload timed to
  the reload. `AimPose` holds the gun in the right hand by a measured offset (`GUN_IN_HAND`, printed by
  `tools/view/grip_probe.gd`), turns the spine so the barrel points exactly at the aim, nudges the other hand onto its
  grip and kicks the arms for a shot. The calculated pose is still used for holster, draw, carried low, and as the
  fallback when the clips are missing. All tests pass (68 firearm checks, the barrel is 0.8 degrees off the aim).
- Pictures reviewed in the game: aim level, about 60 degrees up, about 45 degrees down, a reload in four steps.
- Section 7: a private build from the public repo works end to end (run 48950865045).
- The relay (live Blender window, shell and Python from here) and the REA investigation workflow work.

Seen in the pictures, not yet right:
- Aim steeply down bends the body a lot (the recorded aim-down clip is a bow). Fine for rare moments, to be softened.
- The reaching hand of the reload goes to where the recorded actor kept his magazines, not to our vest pouches.
- Walking with the gun up has not been looked at yet (the upper-body blend is built and the tests pass).
- No recorded draw, holster or walk-with-pistol clips in the free packs: those stay calculated for now.
- The recorded shot clip is not used (it would drag the aim to level at every shot); the kick is put on by code.

Not started: the rest of section 6 (fighter and pistol as scenes, real `.blend` files; the yard is done, see section 14), foot IK, ragdoll blend, armed enemy with the clips.

## 12. Hands on the gun: no more fingers through it (13 December)
The owner saw fingers and hands inside the pistol and the trigger finger off the trigger. Measured against the real pistol
and the character's real skin, the fingers sank 9 to 43 mm into it. What is in the game now:
- `game/tools/grip_solid.gd` turns the gun's own triangles (and the rail light) into a solid: a grid of distances to its surface,
  negative inside, with the other hand's fingers and palm as extra solid shapes.
- `game/tools/grip_fit.gd` (run by `bash tools/fit_grip.sh`, about 7 minutes) uses the character's real skin points of every hand
  and finger bone. For a hand placed on the gun, each finger takes the bend of its three joints that puts its skin on the gun
  with none inside it. The hand's own place is searched from several starting places: palm on the grip on its own side, a firm wrap
  of the three wrapping fingers, thumbs pointing forward along the slide, the shooting hand's index fingertip on the trigger
  (the trigger blade is found in the gun's solid). The supporting hand starts as the mirror image of the shooting hand and
  has to find room around its fingers.
- Result: `res://assets/weapons/<gun>.grip.json` for a real model (written by the private build, after the gear is fitted) and
  `game/data/grip_pistol.json` (committed) for the plain stand-in. `Grip` reads them; `AimPose` places the gun in the right hand and
  the left hand on the gun by two-bone arm IK, and `FistPose` bends the fingers by the fitted numbers (the fingers also close
  towards the middle finger, so the hand does not look like a claw).
- Checked: the deepest any skin sinks is 0.9 mm (real pistol) and 1.4 mm (stand-in) at level aim and 40 degrees up and down, with a
  test in `test_firearm.gd` that fails above 3 mm. The right index fingertip rests within 2 mm of the trigger (7.8 mm for the stand-in).
- The rail light used to float 25 mm below the real pistol; the torch marker in `tools/gear/fit.json` moved it up under the slide.
Not yet right: the wrist twist of the supporting arm and the shooting hand's recorded recoil have not been judged in motion (only the owner can
feel that); the reload still sends the left hand to the recorded magazine place; the thumb of the supporting hand lies over the
slide side rather than against the frame; the stand-in's trigger finger is 8 mm off.

## 13. Gear that sits on the body, not in it (14 to 15 December)

**What was wrong.** The vest, plates and helmet were the real models stretched into a box and then glued to one bone. Nothing made
them fit the body, and a glued piece cannot follow a bending spine. Measured (`tools/gear/gear_probe.py`, every frame of 16
clips, "inside" = more than 2 mm into the body): 23% of the vest's points were inside the body at rest and 24% on average over the
clips (worst frame 46%), the helmet 5%.

**What is done now (`tools/gear/skin_fit.py`, run by the private build after `fit.py`).**
1. *Shape to the body.* A smooth width, depth and shift per height band is searched so that nothing is inside and the cloth hugs the
   body (4 mm clearance); what is still inside is pushed out along the body's surface, spread over the neighbours so the shape stays.
2. *Skin.* Each vertex takes the bone weights of the nearest point of the body, moved onto the bones that piece may follow (the vest
   the spine, neck and collarbones, never the swinging arm; the helmet the head and neck), smoothed over the cloth.
3. *Pose training.* The skinned piece is checked against the body in about 30 poses (3 frames of each of 10 main clips). Whatever
   is inside the body in any pose is pushed out in the resting shape through the skin's own blend of rotations. The push is made
   as smooth as possible and capped at 5 cm, so the cloth swells around an arm instead of tearing. The clips where a limb really
   goes through the gear (the hand into a magazine pouch, falls, heavy hit reactions) are left out of the training on purpose.
4. *Left out.* The goggles, their strap and the microphone boom of the helmet model, and the hair under the helmet (hidden in game).
5. *In the game* (`gear_model.gd`): the skinned mesh is added next to the body mesh with the body's own bind poses, so one skeleton
   moves both. Public builds have no such files and keep the stand-ins.

**What the first online run taught.** The numbers above came from a stale local copy of the character (body and hair only). The
online build's character also has the jacket and trousers as separate meshes, and against that body the same fit gave a vest 1.2%
inside at rest (49 mm deep) and 3.4% on average, so the new check failed the build, as it should. Two causes, both fixed in
`skin_fit.py`: (a) to get out of arms raised across the chest the pose step pushed the vest *into the torso*, so now the standing
shape always wins (whatever sank into the resting body is lifted out after every round); (b) the standing shape was fitted around
the spread arms of the skeleton's standing pose, which made the vest too wide for an arm hanging at the side, so now the standing
shape is fitted to the torso only (`Surface.without(arms)`) and the arms are left to the poses.
**Measured after, on the build's own character** (`gear_probe.py`, 16 clips x 6 frames): vest 0.5% inside at rest, 2.7% on average,
worst frame 13%; plates 0.5% / 2.9% / 12%; helmet 0.0% / 0.0% / 0.0%; belt 0.0% / 2.6% / 26% (heavy hit reaction); pouches
0.0% / 4.1% / 83% (heavy hit reaction: the arm goes into them). `tools/gear/gear_check.py` fails the private build above the
limits written in that file, which were set from these numbers a little high so they catch a regression, not to call it perfect.

**Belt, holster and pouches** (`tools/gear/belt_kit.py`, run by the private build before `skin_fit.py`): the library has no belt
holster, so they are built from the body and from the real pistol: the belt is swept round the waist of the torso (not the hanging
hands) at the waist height with a buckle and keepers; the holster cup is the pistol's own outline cut in 4 mm slices, with 1.6 mm
of play, leather, a flared mouth, a retention strap with a snap and a paddle on the belt; two magazine pouches sit at the left
front with flaps, snaps and pull tabs. All are skinned to the hips and spine; the game wears them in place of the stand-ins.

**Open.** The holster is the weak one: it hangs where the hand rests in the unarmed idle and in the boxing clips, so the hand and
forearm pass through it (idle about 15%, jab up to 80% of its points; its limits in the check are wide on purpose and only stop it
getting worse). Fixing that needs the hand kept off the holster (a small hand offset in the clips) or the holster moved back, and
a look at the real play. The vest's side pouches still swell out beside the arms; plates are not yet stiffer than the vest; the
arms go through the vest in the hit and fall clips.

## 14. The yard is a real scene (18 December)
First piece of section 6 done: the chapter-1 yard (and the test yard) are now Godot scene files you can open in the editor.
- `game/scenes/yard_night.tscn` and `yard_test.tscn` hold every container, barrier, drum, lamp post, wall and light as a node,
  grouped by kind ("Containers", "Barriers", "Lamp posts" ...) with its own position, turn and tint. Open one in the free Godot
  editor, click a prop, and move or turn it by hand.
- `game/scripts/prop.gd` (`Prop`, runs in the editor too): one node per prop. It has a `kind` (which model) and a `tint`; it loads the
  model from `game/assets/props/<kind>.glb`, dresses it with the game's materials, and when the game runs gives it its solid
  collision (so the player and bullets cannot pass through). Nothing but kind, tint and place is saved in the scene.
- `Yard` loads the scene when it exists. The old code still runs for the ground, the lane cables, tape and ground cover, which
  are not props yet. `bash tools/bake_yard.sh` rewrites both scene files from the code layout (use it only to start over: once
  you move things by hand, baking again would undo that).
- Proof: `game/tests/test_area.gd` builds the yard from the scene and from the old code and checks every prop has the same kind,
  tint, position and turn (largest difference 0.00000). All suites pass (movement 28, fight 69, area 27, firearm 83). Pictures
  of the gate, the patch and the lane after the change differ from before by at most 2 of 255 (noise).
- Not verified: the editor view itself (headless editor load runs with no script errors; the owner has to open it on a real PC).

## 15. Real props in the yard (18 December)
The yard props are no longer all made of simple shapes: the build now downloads photo-scanned models from Poly Haven (CC0, so
they may be sold in a game) and puts them in the yard next to the plain ones.
- **What.** `tools/assets/sources.json`, section `models`: three oil drums, a Jersey-style concrete barrier and a flat slab, a tyre
  and wheel rims, a fire hydrant, a rusty bin, a fuse cabinet, a generator with a gas bottle, a propane tank, an aircon unit, a security
  camera, a ladder, a tarpaulin-covered car, a metal rack, ammunition crates, cement bags, bin bags, a jerrycan, a hand truck, a plastic
  crate, a cardboard box, a manhole cover, a "wet floor" sign, a wall lamp, a roller-shutter door, and a Victorian street lamp (kept for the city
  streets). The big kits (chain-link fence, electricity poles, fire escape, factory and apartment facades) are only listed so their parts can be chosen.
- **How.** `fetch.py` downloads each model. `tools/assets/models.py` (Blender) joins its parts, thins heavy meshes to a triangle budget (the
  game has to run on weak graphics cards), turns it the right way up, stands it on the ground with its origin in the middle of its base and
  writes `<name>.glb` over the plain prop of the same name (or as a new kind). A model that cannot be downloaded leaves the plain prop in place,
  so nothing breaks on a machine that cannot reach Poly Haven.
- **In the game.** `Prop` keeps the model's own photo textures (materials named `photo_...`), builds its solid shape from the model's measured size,
  and falls back to the plain prop when needed. Placement is in the scene files (`game/scenes/yard_night.tscn`), the new things in `Yard._night_details`.
- **Looking at them quickly.** The `models` workflow (a few minutes) converts the models and publishes them to the throwaway `ci-models` branch;
  `game/tools/prop_sheet.gd` renders any of them on a plain floor (`xvfb-run godot ... --script res://tools/prop_sheet.gd -- <out> <kinds...>`).
  The full online build takes about two hours.
- **Costs.** About 60 MB of textures in the Windows build and roughly 200,000 triangles more in the night yard; only real hardware can say what that does
  to the frame rate.
- **Not done.** Fence, poles and facades from the kits; warehouse, hut, skyline and containers are still made of plain shapes; props do not cast a
  contact shadow on the ground, so some look as if they hover (the skip, the car).
