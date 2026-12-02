# Tools and graphics plan

## Used in the game now
| Tool or source | What it does here |
|---|---|
| Godot 4.7.2 (Forward+, Jolt physics) | The game: movement, camera, lighting, wet ground, menus |
| Blender (`bpy`) 5.3.0 | Builds the character and every object in the test yard from code |
| MPFB with the MakeHuman system pack | Body, skeleton, skin, eyes, teeth and clothes. The pack's hairstyles looked like wigs, so the cropped haircut is our own code |
| CMU motion capture + `tools/character/motion.py` | Standing, walking, jogging and sprinting from real recordings |
| Poly Haven | Photo-scanned surface textures and the sunset sky, downloaded by GitHub |
| GitHub Actions | Downloads assets, builds, tests, renders pictures and video, exports for Windows |
| NumPy, OpenCV, FFmpeg, ImageMagick | Texture preparation, pictures and video |

The Claude workspace cannot reach the asset websites, so a build there uses plain stand-in textures,
sky and clothing. GitHub builds use the real downloads and stop if one is missing.

Other tools below are installed and tested but not yet used in the game.

## The owner's asset library (`richid-stack/Game-assets-new`, public)
The owner collected free packs into the Releases of a separate public repository: 11 releases, 74 downloads,
11.9 GB. Everything in it is CC0, public domain or MIT, so all of it is **Ship** tier. The Claude workspace can
read the lists (`library` workflow, branch `ci-library`) but cannot download the zips, so GitHub opens the packs
we pick (`probe-pack` workflow, branch `ci-probe`) and a build pulls them when we use them.
**Nothing from the library is in the game yet.**

| Pack (release) | What it holds | Licence | Plan |
|---|---|---|---|
| Quaternius Universal Animation Library 1 and 2 (animation) | About 250 clips on one skeleton: punches, kicks, dodges, hit reactions, deaths, melee combos, block, pistol | CC0 | Combat animation for milestone 2, instead of Mixamo |
| ZenXChaos third-person shooter animations (animation) | Revolver and shotgun aim, shoot and reload; hit reactions and deaths. Made for Unity, no rifle | Public domain (Unlicense) | Firearm handling, milestone 3, after retargeting |
| Microsoft Rocketbox avatars (characters) | Over 100 rigged adults, children and workers | MIT: credit required in the game | Enemies, crowds, townspeople |
| Rocketbox animations (animation) | Large set of body motions | MIT: credit required | Crowd and background movement |
| Poly Haven and ambientCG textures; Poly Haven sky images and models (materials, environments) | Photo-scanned surfaces, real skies, props | CC0 | More surfaces and lighting for milestone 4 |
| Free Firearm Sound Library, Warfork, sfx-kit, Soundza, plinkfx, ambience, Kenney audio (audio) | Real gunshots and mechanics, hits, ambience, music | CC0 | Sound for milestones 3 and 4 |
| Kenney and shooter-library weapons, vehicles, buildings, nature; fps-kit | Low-detail models | CC0 | Placeholders only; hero items are rebuilt later |
| MakeHuman characters and clothing (characters, clothing) | More bodies and outfits | CC0, some CC BY (credit inside each pack) | Variety for non-hero characters |

Poly Haven's live service asks for a "Powered by Poly Haven" credit and its own app name in requests; we do not
call it. We use files already downloaded into the library, which are CC0.

## The Hollowpine release (this repository's own Releases, public)
The owner added two releases here on 2 December 2026. They were opened on GitHub and only a text report was kept;
none of the files is in the repository or the game.

| Release | What it holds | Tier and problem |
|---|---|---|
| `Annimate` (730 `.fbx` clips, 2.2 GB unpacked) | 29 clips exported straight from Mixamo; about 640 clips from Rokoko's free mocap packs (fight, pistol, rifle, shotgun, idle, walk and run, dance, two-person fight scenes); 35 clips from a motion-library set by "ERJA" | **Mixamo:** Ship for use in the game, but its terms forbid any free distribution of the raw files, and a public Release is free distribution. **Rokoko:** the page offering it allows commercial use in games and says nothing about passing the raw files on. **ERJA set:** no licence found in the files. |
| `weapons` (5 `.glb` guns and a "Halo battle rifle" pack) | Real-gun models of unknown origin, no licence files | **Unknown** until the source and licence are known, so Prototype at best. The Halo rifle copies another company's game weapon: **Never**. Real gun brands can also need permission in a sold game |

An unfinished browser download (`Unconfirmed....crdownload`, 75 MB) is in `Annimate` and is ignored.
Fix before any of these are used: make the repository private (then raw files stay out of public view), or move them
to a private place. Releases of a public repository can be downloaded by anyone with the link, whatever the owner's
profile settings.

## Graphics hardware
- Development needs no GPU: previews use software Vulkan (slow, appearance only).
- Performance testing uses a real laptop with the Windows build.
- Options if we later need a build-side GPU: GitHub GPU runners (Team or Enterprise plans only, paid),
  a self-hosted runner (risky on a public repository), or a rented cloud GPU (paid).

## Known gaps to photorealism
- Character: skin, face, eyes and clothing are from a free base-human pack. A film-quality hero needs a
  sculpted or scanned head, better cloth and a skin shader of our own.
- Objects are modelled from code: good for hard surfaces, plain next to scanned or hand-sculpted models.
- No vegetation worth the name, no sea, no crowds, vehicles, voice, sound effects or music yet.
- Frame rate is unmeasured: only real hardware can tell.

## How previews reach the developer
The Claude workspace cannot download GitHub Actions artifacts (their storage host is blocked), so CI also
publishes screenshots and the render log to the generated `ci-previews` branch. The owner can download
artifacts normally from the Actions tab.

## Studio extras (`tools/setup_studio.sh`, checked by the `studio-check` workflow)
| Tool | Use | Result |
|---|---|---|
| MPFB + CMU motion capture + `tools/anim/retarget.py` | Rig a human and apply recorded movement | A boxing clip played on a test character in Godot (early test; fighting is not in the game yet) |
| Material Maker 1.8 | Free alternative for procedural materials (not a painting equivalent of Substance 3D Painter) | Exports colour, normal and ORM maps from the command line; needs a timeout and retry |
| Kokoro | Synthetic placeholder voice | Generates a line |
| Rhubarb 1.14.0 | Mouth shapes from audio | Produces timed shapes; not yet driving a face |
| MediaPipe 0.10.14 | Movement from filmed video | Reads a pose from a rendered picture, offline, with its bundled model. Not yet tried on real footage; face and hand models are bundled but untested; turning 2D video into usable combat animation is still to be built |
| gdtoolkit 4.5.0 | Checks and formats Godot code | Installs and runs |
| Rigify (ships with Blender) | Full animation control rig | Generates a human rig |
| FBX import and export (ships with Blender) | Mixamo and most bought animation use FBX | A test object survives a round trip; no Mixamo file tried |
| Building Tools | Floors, roofs, windows and doors for buildings | Generates floors and a roof; windows and doors untried |
| Expy Kit | Converting between character rigs | Registers; conversion untried |
| Blender lighting images (8, CC0, Poly Haven) | Realistic sky and room lighting | Present in the installed package; not yet used |

## Godot add-ons (`tools/setup_addons.sh`, checked by `tools/addons_check.sh`)
Each is pinned and made to do a small job in Godot 4.7.2. Passing means it works, not that it is tuned or
used in the game yet.

| Add-on | Job it did in the test |
|---|---|
| Terrain3D 1.1.0 | Loads in Godot 4.7.2 headless |
| LimboAI 1.8.1 | Ran a behaviour tree to success |
| Dialogue Manager 4.2.0 | Compiled a script and returned the first line |
| Phantom Camera 0.12 | Camera followed a target at a set offset |
| Road Generator 0.9.5 | Built road geometry between two points |
| Godot Easy Vehicle Physics | Car drove under throttle |
| Sky3D 2.1.0 | Built sun, moon, sky dome and clock |
| ProtonScatter | Scattered 50 copies of an object |
| Nexus Resonance 1.0.0 | Library loaded and a sound player was created; **no audio has been heard or measured** |
| Debug Menu 1.2.0 | Loaded |
| GUT 9.7.1 | Ran a test |

The editor prints one error from Phantom Camera's online update check, which cannot reach its server here.

## Looked at, not installed
| Item | State |
|---|---|
| GodotOceanWaves (open sea) | Two fixes for Godot 4.7 remove its errors, but the sea still renders flat. Revisit for the port |
| Godot motion matching | No ready-made binaries found; must be compiled. Revisit when movement needs it |
| Godot Steam Audio (stechyo) | Release file names could not be read; Nexus Resonance used instead |
| Rokoko Blender add-on | Aimed at their capture hardware; our own retargeting covers the need so far |
| ambientCG, Kenney, OpenStreetMap data, Gaea (Godot) | Useful later, when we need more materials, filler objects, street layouts or terrain |
| Godot Agent Kit, Blender MCP, Dialogic, CharMorph, Spatial Gardener, CloudRig, BlenderGIS | Skipped for now: overlap with what we have or add nothing to this way of working |

## Downloads that need the owner
| What | Why it matters | Where |
|---|---|---|
| Mixamo animations (Adobe sign-in) | Fight movements. Raw files must not be public: make the repository private first | https://www.mixamo.com |
| Moveset Free (check its terms on download) | More fight movements | https://nomicrostudio.itch.io/moveset-free |
| Sonniss GDC game audio bundle (royalty-free per Sonniss, several GB) | Recorded sound effects; GitHub may be able to fetch it, not yet tried | https://gdc.sonniss.com |
| MakeHuman "Faceunits 01" (licence not stated on its page) | Facial expressions, so lip sync can drive a face | https://static.makehumancommunity.org/assets/assetpacks/faceunits01.html |

Upload route: attach the files to a Release on this repository (each file under 2 GB). Release files of a
public repository are public, so only attach files whose terms allow sharing.

## Requested tools that cannot run in the cloud workspace
| Tool | Why | Route |
|---|---|---|
| Unreal Engine 5 | No GPU, small disk and memory; source and images need an Epic-linked GitHub account | A capable Windows PC |
| MetaHuman | Made inside Unreal Editor | The same PC, then export to the engine |
| Mixamo | Web service with Adobe sign-in | Owner downloads in a browser; do not commit raw files to a public repository |
| Cascadeur, Auto-Rig Pro, Faceit, FMOD, Wwise | Desktop software with its own licence or price | Owner's PC if wanted later; check each licence |
| Substance 3D Painter | Paid licence and a GPU | Owner's PC if bought; otherwise Blender painting and Material Maker |
