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
