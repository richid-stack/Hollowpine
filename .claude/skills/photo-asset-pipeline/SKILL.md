---
name: photo-asset-pipeline
description: Use when adding or changing a photo-scanned model, texture or other third-party asset in Hollowpine, including licence checks and CREDITS.md.
---
# Adding a real asset

1. Licence first. Ship: may be sold (CC0, MIT, Apache, CC BY with credit, royalty-free or bought). Prototype: never in this public
   repo or its builds. Never: ripped or forbidden. Record source, licence and tier in `CREDITS.md`.
2. Add it to `tools/assets/sources.json`; `fetch.py` downloads, `models.py` converts (keep/drop parts, `tris` budget, rotation, pivot).
3. Run the `models.yml` workflow and look at the report and a prop sheet: scale, upright, on the ground, one clean variant.
4. Materials named `photo_*` keep their textures. A missing download must leave the plain prop working.
5. `game/assets/` is not committed. Raw files that may not be redistributed never go into a public repo or release.
