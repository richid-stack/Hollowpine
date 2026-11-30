# Tools and graphics plan

| Tool | Version | Use | Checked |
|---|---|---|---|
| Godot | 4.7.2 | Engine, Forward+ renderer | Renders a preview and exports the Windows build on GitHub |
| Blender (`bpy`) | 5.3.0 | Models, texture baking, Cycles reference renders | CPU Cycles render ran |
| NumPy, SciPy, Pillow, OpenCV, scikit-image | pinned in `tools/setup.sh` | Texture generation and processing | Imported |
| trimesh, opensimplex | pinned | Mesh checks, terrain noise | Imported |
| FFmpeg, ImageMagick, SoX | Ubuntu packages | Video, image and audio processing | Installed |
| Terrain3D | 1.1.0 | Large detailed terrain | Loads in Godot 4.7.2 headless; not yet used |
| MPFB (MakeHuman) | pinned commit | Human base meshes | Creates a base body; no skin, hair, clothes or animation yet |

## Graphics hardware
- Development needs no GPU: previews use software Vulkan (slow, appearance only).
- Performance testing uses a real laptop with the Windows build.
- Options if we later need a build-side GPU: GitHub GPU runners (Team or Enterprise plans only, paid),
  a self-hosted runner (risky on a public repository), or a rented cloud GPU (paid).

## Known gaps to photorealism
- Scanned (photo-based) surface textures and models: needs CC0 packs added to the repo.
- Foliage still reads as flat cards up close; water does not reflect distant trees.
- Realistic characters, animation, voice and music.

## How previews reach the developer
The Claude workspace cannot download GitHub Actions artifacts (their storage host is blocked), so CI also
publishes screenshots and the render log to the generated `ci-previews` branch. The owner can download
artifacts normally from the Actions tab.

## Studio extras (`tools/setup_studio.sh`, checked by the `studio-check` workflow)
| Tool | Use | Result |
|---|---|---|
| MPFB + CMU motion capture + `tools/anim/retarget.py` | Rig a human and apply recorded movement | A boxing clip played on a character in Godot. Body, clothes, face and hands are placeholders |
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
| Godot motion matching | No ready-made binaries found; must be compiled. Revisit when building movement |
| Godot Steam Audio (stechyo) | Release file names could not be read; Nexus Resonance used instead |
| Rokoko Blender add-on | Aimed at their capture hardware; our own retargeting covers the need so far |

## Downloads the owner would need to fetch (their hosts are blocked here)
| What | Why it matters | Where |
|---|---|---|
| MakeHuman system assets (CC0, about 267 MB) | Hair, skin, eyes, teeth and clothes for our characters | https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html |
| MakeHuman "Faceunits 01" (about 0.2 MB; licence not stated on its page) | Facial expressions, so lip sync can drive a face | https://static.makehumancommunity.org/assets/assetpacks/faceunits01.html |
| Sonniss GDC game audio bundle (royalty-free per Sonniss, about 7.5 GB for 2026; read the terms) | Recorded sound effects | https://gdc.sonniss.com |

Upload route: attach the files to a Release on this repository (each file under 2 GB). The repository is
public, so only attach files whose terms allow sharing; Mixamo files and other no-redistribution files
need the repository to be private first.

## Requested tools that cannot run in the cloud workspace
| Tool | Why | Route |
|---|---|---|
| Unreal Engine 5 | No GPU, small disk and memory; source and images need an Epic-linked GitHub account | A capable Windows PC |
| MetaHuman | Made inside Unreal Editor | The same PC, then export to the engine |
| Mixamo | Web service with Adobe sign-in | Owner downloads in a browser; do not commit raw files to a public repository |
| Substance 3D Painter | Paid licence and a GPU | Owner's PC if bought; otherwise Blender painting and Material Maker |
