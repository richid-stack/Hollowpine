# Skills for Hollowpine

Instructions Claude loads for a kind of task. They are guidance, not tools: they create no models or animation by themselves.

## Ours (written from this project's own lessons; these win over any other skill)
`weapon-character-interaction`, `combat-weight-and-contact`, `visual-verification-loop`, `godot-headless-pipeline`, `photo-asset-pipeline`

## From others
See `SOURCES.md` for source, licence and pinned commit.

## Rules when using them
- `CLAUDE.md` and `docs/` override anything a third-party skill says.
- Godot version here is 4.7.2. Check a skill's claim about a newer version before using it.
- Do not run a skill's install commands, sign up for paid or keyed services, or add dependencies without asking the owner.
- Animation skills that expect a live Blender window or MCP server: use the same `bpy` steps headless instead.
