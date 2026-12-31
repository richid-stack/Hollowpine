# Third-party tools and data

Except the agent skills, nothing below is committed to this repository; the setup scripts download it. Check each licence again before release.

| Item | Use | Licence (as stated by its source) | Source |
|---|---|---|---|
| Godot Engine | Game engine | MIT | https://github.com/godotengine/godot |
| Blender (`bpy`) | Asset creation | GPL (covers the tool, not what is made with it) | https://www.blender.org |
| Terrain3D | Terrain | MIT | https://github.com/TokisanGames/Terrain3D |
| MPFB / MakeHuman | Human base meshes | Code GPL; bundled assets CC0 | https://github.com/makehumancommunity/mpfb2 |
| CMU motion capture (BVH conversion by B. Hahne) | Walk, jog, sprint and idle animation; the fight moves (punches, kick, guard, knockdown, getting up) | "Free for use in research and commercial projects"; no further restrictions from the converter. Data from mocap.cs.cmu.edu, funded by NSF EIA-0196217 | https://github.com/una-dinosauria/cmu-mocap |
| Material Maker | Procedural materials | MIT | https://github.com/RodZill4/material-maker |
| Rhubarb Lip Sync | Lip sync data | MIT | https://github.com/DanielSWolf/rhubarb-lip-sync |
| kokoro-onnx and Kokoro model | Placeholder voice | MIT (code), Apache 2.0 (model) | https://github.com/thewh1teagle/kokoro-onnx |
| MediaPipe | Pose tracking | Apache 2.0 | https://github.com/google-ai-edge/mediapipe |
| gdtoolkit | Code checking | MIT | https://github.com/Scony/godot-gdscript-toolkit |
| MakeHuman system assets pack (`tools/assets/fetch.py`) | Character skin, eyes, hair, teeth, clothes and shoes | CC0 | https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html |
| Poly Haven textures and sky (listed in `tools/assets/sources.json`) | Photo-scanned surfaces and sky lighting | CC0 | https://polyhaven.com |
| Poly Haven 3D models (listed under `models` in `tools/assets/sources.json`: oil barrels Barrel_01, Barrel_02, barrel_03; concrete_road_barrier and concrete_road_barrier_02; old_tyre; rusted_wheel_rim_01; fire_hydrant; metal_trash_can; utility_box_02; portable_generator; small_lpg_tank; ladder_sectioned_01; cardboard_box_01; security_camera_01; exterior_aircon_unit; water_manhole_cover; second batch: street_lamp_01, covered_car, wooden_military_crate, cement_bag, trashbag, metal_jerrycan_green, hand_truck, worn_metal_rack, plastic_crate_02, propane_tank, WetFloorSign_01, industrial_wall_lamp, rollershutter_door, and the kits modular_chainlink_fence, modular_electricity_poles, modular_fire_escape, modular_factory_facade, modular_urban_apartments_facade) | Yard props, downloaded at build time and converted by `tools/assets/models.py` | CC0 (Ship tier). Poly Haven asks commercial users of its API to support it: before any sale, check their current API terms or switch the download to a manual one | https://polyhaven.com/models |
| Building Tools (Blender) | Buildings | MIT | https://github.com/ranjian0/building_tools |
| Expy Kit (Blender) | Rig conversion | GPL v3 (covers the tool) | https://github.com/pKrime/Expy-Kit |
| Rigify, FBX, Cycles (ship with Blender) | Rigging, file import, rendering | GPL (covers the tool) | https://www.blender.org |
| Lighting images bundled with Blender | Sky and room lighting | CC0, by Greg Zaal (Poly Haven) | Inside the `bpy` package, `datafiles/studiolights/world` |

## Agent skills (committed, in `.claude/skills/`; pinned commits in `SOURCES.md`)

| Item | Use | Licence | Source |
|---|---|---|---|
| GodotPrompter | Development only, not in the game: Godot skills in `.claude/skills/` | MIT (Ship tier) | https://github.com/jame581/GodotPrompter |
| godot-skill | Development only, not in the game: Godot toolkit skill in `.claude/skills/` | MIT (Ship tier) | https://github.com/haxqer/godot-skill |
| awesome-gamedev-agent-skills | Development only, not in the game: game design disciplines in `.claude/skills/` | Apache 2.0 (Ship tier) | https://github.com/gamedev-skills/awesome-gamedev-agent-skills |
| ForgeSkills | Development only, not in the game: production and visual quality skills in `.claude/skills/` | Apache 2.0 (Ship tier) | https://github.com/sekaikx/ForgeSkills |
| blender-skills | Development only, not in the game: Blender skills in `.claude/skills/` | MIT (Ship tier) | https://github.com/el4cteo/blender-skills |
| blender-game-skills | Development only, not in the game: image to 3D skill in `.claude/skills/` | MIT (Ship tier) | https://github.com/majidmanzarpour/blender-game-skills |
| keyframe-coach | Development only, not in the game: animation skill in `.claude/skills/` | MIT (Ship tier) | https://github.com/Guilherme-M-Mateus/keyframe-coach |
| blender-skills (set-dressing) | Development only, not in the game: set dressing skill in `.claude/skills/` | MIT (Ship tier) | https://github.com/arjun988/blender-skills |

## Godot add-ons (`tools/setup_addons.sh`)

| Add-on | Use | Licence | Source |
|---|---|---|---|
| LimboAI 1.8.1 | Enemy behaviour | MIT | https://github.com/limbonaut/limboai |
| Phantom Camera 0.12 | Game and cutscene cameras | MIT | https://github.com/ramokz/phantom-camera |
| Dialogue Manager 4.2.0 | Branching conversations | MIT | https://github.com/nathanhoad/godot_dialogue_manager |
| Nexus Resonance 1.0.0 (includes Valve's Steam Audio libraries) | Sound that reacts to walls and rooms | MIT; check Steam Audio's own terms before release | https://github.com/undomick/godot-nexus-resonance |
| ProtonScatter | Scattering props and plants | MIT (demo art removed: Textures.com terms) | https://github.com/HungryProton/scatter |
| Road Generator 0.9.5 | Streets and highways | MIT | https://github.com/TheDuckCow/godot-road-generator |
| Godot Easy Vehicle Physics | Driving | MIT; demo car model from Kenney Car Kit | https://github.com/DAShoe1/Godot-Easy-Vehicle-Physics |
| Sky3D 2.1.0 | Day and night sky | MIT; **Milky Way image is CC BY 4.0 (ESO/S. Brunier), moon map MIT (GPoSM)** | https://github.com/TokisanGames/Sky3D |
| Debug Menu 1.2.0 | Frame-rate overlay | MIT | https://github.com/godot-extended-libraries/godot-debug-menu |
| GUT 9.7.1 | Automated tests | MIT | https://github.com/bitwes/Gut |

## Tiers (rule in `CLAUDE.md`)
Everything listed above is **Ship** tier on the licences stated; nothing is Prototype tier yet. Before release:
credit the CC BY Milky Way image in Sky3D (or replace it) and confirm Steam Audio's terms.
Left out on purpose: ProtonScatter's demo art (its textures may not be redistributed).

## Owner's asset library (`richid-stack/Game-assets-new`)
Packs gathered by the owner. **None is used in the game yet**; each entry below becomes an in-game credit when it is.
All are **Ship** tier. Source records and per-item licences are in that repository's `assets-index` release.

| Pack | Licence | Credit needed in the game |
|---|---|---|
| Universal Animation Library 1 and 2, Quaternius | CC0 | No (listed anyway) |
| Third-person shooter animation sets, ZenXChaos / Montray Davis | Unlicense (public domain) | No |
| Microsoft Rocketbox avatars and animations | MIT | **Yes**, keep Microsoft's notice |
| Kenney packs; Quaternius packs in the shooter asset library | CC0 | No |
| Poly Haven; ambientCG | CC0 | No |
| The Free Firearm Sound Library (Ben Jaszczak, Brian Nelson, Kevin Heras, Matthew Nanney, Still North Media) | CC0 | No |
| Team Forbidden (Warfork), Wyzowl, Soundza, plinkfx, garsipal, Maximiliano Stradex sounds | CC0 | No |
| MakeHuman community characters and clothing | CC0 and CC BY | **Yes** for CC BY items (author named inside each pack) |

## Owner's private asset library (`richid-stack/Game-Asset`)
A second library, kept in a **private** repository because some of its files must not be redistributed in the open.
Nothing from it is stored in this repository, its Releases or its public builds; the game looks for the files at
`game/assets/` on the machine that builds it and stays silent where they are missing. Today that is the fight sounds
(punch and kick impacts, swings, guard hits, falls), the night yard's sounds (footsteps on concrete and in puddles,
harbour, insects and town hum that play in a loop, a far-off ship's horn and dog), the men's bodies (breathing,
grunts, the rustle of cloth) and the pistol (shots, reload, holster, casings, bullet impacts, a bullet passing, the torch switch),
cut from sound-effect recordings the library lists as CC0 or CC BY. Both are **Ship** tier. Two of the night yard's recordings are CC BY and need a credit in
the game: "city hum night" by klankbeeld and "Room tone night street dog barking far" by LiquidGravitySound. So are the
pistol's: OGsoundFX, paulnorthyorks, EvanBoyerman, EminYILDIRIM, Fr3yr, duckduckpony, Sophia_C, CodyGudmundsen,
Benboncan, PoundSoundUK, kMoon and CGEffex (the private build writes every title, author, licence and page, with the rest, into `SOUND-SOURCES.txt` next to the game). The library's own index names the author of every file and says where it came from;
the CC BY authors will be credited in the game's credits screen. That per-file list stays in the private repository.

### Gun, vest and helmet models from the private library
Three 3D models from the private library's Sketchfab folder, all **CC BY 4.0** (**Ship** tier, with the credit below). They are
fetched and fitted to the character (`tools/gear/fit.py`, numbers in `tools/gear/fit.json`) only by the private build; the
public repository and public builds use the box-built stand-ins instead. The private build writes the same list into
`MODEL-SOURCES.txt` next to the game, and the game's credits screen needs it.

| Model | Author | Source |
|---|---|---|
| "Springfield XD-MOD2 - Tan" (the pistol) | Orshia 3D | https://sketchfab.com/3d-models/none-0a775c7a54b7484a8d5be57d986cf00d |
| "Modern Tactical Vest / Plate Carrier" (vest and plates) | Exactly | https://sketchfab.com/3d-models/none-abe8e567ae72431384ee7535845b6f45 |
| "PBR Tactical Helmet" (helmet, mask and glasses left out) | Simon Coenen | https://sketchfab.com/3d-models/none-ad5de2de22af429cbcaf2a96e3520b80 |

## Private library (never in this repository, its builds or its Releases)
The owner's private repository holds material that may not be redistributed. A build made with it is private too.

| Item | Use | Terms | Tier |
|---|---|---|---|
| Mixamo animations (Adobe), via the private library | Fight moves: guard, punches, kick, hit reactions, knockdown, getting up (`tools/character/combat_mixamo.json`; clip folder given with `MIXAMO_DIR=`) | Adobe Mixamo: free for commercial games; the raw files must not be redistributed, so they stay out of the repository and public builds. The moves baked into a game are not raw files | Ship, in private builds only |

## Files in this repository's own Releases (not used in the game; see `docs/TOOLS.md`)
| Item | Licence or terms found | Tier |
|---|---|---|
| Mixamo animations (29 clips in `Annimate`) | Adobe Mixamo: free for commercial games; raw files must not be distributed | Ship for use, **never in a public repository or Release** (Release is public today: fix first) |
| Rokoko free mocap packs (in `Annimate`) | Rokoko: "including for commercial use" in games; redistribution not stated | Ship for use; keep the raw files private until redistribution is confirmed |
| ERJA motion library (35 clips in `Annimate`) | None found | Unknown: do not use until the source and licence are known |
| Gun models in `weapons` | None found | Unknown, Prototype at best; do not use |
| Halo battle rifle in `weapons` | Another company's game weapon | **Never** |

## Town models (private builds only)

From the private library's Sketchfab folders, all **CC BY 4.0** (**Ship** tier with this credit). Like the rest of that
library they are never committed here and appear only in private builds (`tools/city_private.py`). The car carries a
maker's badge (a trademark): replace or de-badge it before any sale.

| Model | Sketchfab id |
|---|---|
| "2014 Toyota Corolla E180 EU (with interior)" (wheels cut apart) | 36f95efb0585464cae43a25a3b3392e8 |
| "Realistic Palm Tree 4 Free", "Realistic Palm Tree Free" | 917c18d6b2d04d33950dea6e20bc074f, 39052ea764c945858449e699318efa53 |
| "13.8kv Power Pole" | 13b1a28037914b439da6dd4b0e97c19e |

Each model's author is named in the `ATTRIBUTION.txt` that the build copies into `MODEL-SOURCES.txt`.
