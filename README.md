# Hollowpine

A grounded third-person action thriller (working title), built with Godot 4.7.2 and Blender for Windows PCs.

**Status:** first fight, in the first area. You start at the gate of a night-time container yard in Port Meridian,
walk across it to a floodlit lane, and meet a man who waits in the dark at the far end of it. Punches, a kick, a
guard, a dodge, stamina and a knockout. No story yet. The sound (fight, footsteps, breathing, grunts, harbour and night ambience) is
only in builds made with the owner's private sound library; the public build is silent.

## Play the latest build (Windows)
1. Open the **Actions** tab (sign in to GitHub).
2. Click the newest green **build** run.
3. Under **Artifacts**, download **Hollowpine-windows** and unzip it. Builds are kept for 3 days;
   to make a fresh one, open the **build** workflow and press **Run workflow**.
4. Run `Hollowpine.exe`. The build is unsigned, so Windows may warn you: **More info → Run anyway**.

## Controls
| Action | Keyboard and mouse | Controller |
|---|---|---|
| Move | WASD or arrow keys | Left stick |
| Look | Mouse | Right stick |
| Sprint | Shift | Press left stick or left shoulder button |
| Walk | Ctrl or Alt | Push the stick gently |
| Swap shoulder | Q | Press right stick |
| Punch (tap three times for jab, cross, straight) | Left mouse button | X |
| Heavy punch | E | Y |
| Kick | F | B |
| Guard (raise just before a blow to parry it) | Right mouse button | Left trigger |
| Dodge | Space | A |
| Fight again after a knockout | R | Back |
| Menu (graphics level, full screen, quit) | Esc | Start |
| Full screen / frame rate | F11 / F3 | |

If it runs slowly, open the menu and lower the graphics level.

## Documents
- [Roadmap](docs/ROADMAP.md)
- [Story state](docs/STORY.md)
- [Tools and graphics plan](docs/TOOLS.md)
- [Third-party credits](CREDITS.md)

## Layout
`game/` Godot project · `tools/` setup, asset builders, tests, build scripts · `docs/` design

## Building it
`bash tools/setup.sh --extras`, then `bash tools/build_assets.sh`, `bash tools/test.sh`,
`bash tools/preview.sh`, `bash tools/export_windows.sh`.
