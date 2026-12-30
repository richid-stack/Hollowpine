---
name: godot-headless-pipeline
description: Use when building, testing, rendering or exporting Hollowpine without a screen, or when a Godot script or CI run misbehaves.
---
# Building without the owner's PC

- Setup: `bash tools/setup.sh --extras`, then `bash tools/build_assets.sh`. Test: `bash tools/test.sh`. Export: `bash tools/export_windows.sh`.
- Workflows in `.github/workflows/`: `build.yml` (long, full), `models.yml` (quick model conversion to the `ci-models` branch),
  `assets.yml` (catalogue to `ci-assets`). Private builds: see `private-build.yml` and the `[private-build]` commit tag.
- Trap: in a `SceneTree` tool's `_initialize`, added nodes get `_ready` only after `await process_frame`.
- Background processes die when a turn ends: poll long renders inside the turn.
- The workspace cannot reach Poly Haven or Hugging Face; download on a GitHub runner and pass results through a branch.
- Workflow artifact zips cannot be downloaded from the workspace; publish to a branch.
