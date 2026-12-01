# Third-party tools and data

Nothing below is committed to this repository; the setup scripts download it. Check each licence again before release.

| Item | Use | Licence (as stated by its source) | Source |
|---|---|---|---|
| Godot Engine | Game engine | MIT | https://github.com/godotengine/godot |
| Blender (`bpy`) | Asset creation | GPL (covers the tool, not what is made with it) | https://www.blender.org |
| Terrain3D | Terrain | MIT | https://github.com/TokisanGames/Terrain3D |
| MPFB / MakeHuman | Human base meshes | Code GPL; bundled assets CC0 | https://github.com/makehumancommunity/mpfb2 |
| CMU motion capture (BVH conversion by B. Hahne) | Walk, jog, sprint and idle animation; fight clips for later | "Free for use in research and commercial projects"; no further restrictions from the converter. Data from mocap.cs.cmu.edu, funded by NSF EIA-0196217 | https://github.com/una-dinosauria/cmu-mocap |
| Material Maker | Procedural materials | MIT | https://github.com/RodZill4/material-maker |
| Rhubarb Lip Sync | Lip sync data | MIT | https://github.com/DanielSWolf/rhubarb-lip-sync |
| kokoro-onnx and Kokoro model | Placeholder voice | MIT (code), Apache 2.0 (model) | https://github.com/thewh1teagle/kokoro-onnx |
| MediaPipe | Pose tracking | Apache 2.0 | https://github.com/google-ai-edge/mediapipe |
| gdtoolkit | Code checking | MIT | https://github.com/Scony/godot-gdscript-toolkit |
| MakeHuman system assets pack (`tools/assets/fetch.py`) | Character skin, eyes, hair, teeth, clothes and shoes | CC0 | https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html |
| Poly Haven textures and sky (listed in `tools/assets/sources.json`) | Photo-scanned surfaces and sky lighting | CC0 | https://polyhaven.com |
| Building Tools (Blender) | Buildings | MIT | https://github.com/ranjian0/building_tools |
| Expy Kit (Blender) | Rig conversion | GPL v3 (covers the tool) | https://github.com/pKrime/Expy-Kit |
| Rigify, FBX, Cycles (ship with Blender) | Rigging, file import, rendering | GPL (covers the tool) | https://www.blender.org |
| Lighting images bundled with Blender | Sky and room lighting | CC0, by Greg Zaal (Poly Haven) | Inside the `bpy` package, `datafiles/studiolights/world` |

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
