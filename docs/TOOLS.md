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
| MediaPipe 1.2.3 | Movement from filmed video | Library installs; no model file yet, untested on video |

## Requested tools that cannot run in the cloud workspace
| Tool | Why | Route |
|---|---|---|
| Unreal Engine 5 | No GPU, small disk and memory; source and images need an Epic-linked GitHub account | A capable Windows PC |
| MetaHuman | Made inside Unreal Editor | The same PC, then export to the engine |
| Mixamo | Web service with Adobe sign-in | Owner downloads in a browser; do not commit raw files to a public repository |
| Substance 3D Painter | Paid licence and a GPU | Owner's PC if bought; otherwise Blender painting and Material Maker |
