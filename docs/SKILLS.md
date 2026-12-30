# Skills audit (30 December 2026)

Decision: Hollowpine stays on Godot.

A skill is a set of written instructions Claude loads for a kind of task. It improves how the work is approached. It does not
create models or animation, and none of the third-party skills has yet been proven on this game.

## Installed (in `.claude/skills/`)
90 skills: 5 written for Hollowpine, 85 from others. Sources, licences and pinned commits: `.claude/skills/SOURCES.md`.

| From | Count | Covers |
|---|---|---|
| Hollowpine (ours) | 5 | gun grip and gear, combat weight, checking pictures, building without a PC, real assets |
| jame581/GodotPrompter | 37 | Godot 3D, animation, AI, camera, audio, UI, physics, performance, testing, add-ons we use |
| haxqer/godot-skill | 1 | Godot project tools (says verified on 4.7) |
| gamedev-skills | 8 | level design, game feel, camera, enemy AI, audio, physics, performance |
| sekaikx/ForgeSkills | 17 | art direction, lighting, impact effects, visual checking, animation, debugging |
| el4cteo/blender-skills | 19 | rigging, clothing, materials, lighting, baking, asset checks |
| majidmanzarpour | 1 | image to 3D asset |
| keyframe-coach | 1 | animation principles |
| arjun988 | 1 | set dressing and environmental storytelling |

Checked before copying: repository downloaded, licence present, files searched for risky patterns (piping downloads into a shell,
reading secrets, hidden instructions, destructive commands). This is a pattern search and a selection review, not a line-by-line
read of every file. Hooks and plugin settings were not installed.

## Left out
- ra100/blender-claude-plugin (in the suggested list; MIT): covers the same ground as el4cteo's set.
- wshobson/agents: one Godot skill, already covered.
- kevinbadi/blender-skills: no licence file, so it may not be copied into a public repository.
- Other engines, 2D, mobile, web, multiplayer, C#, VR and art styles we do not use.
- Godot MCP and Blender MCP servers: they drive a running editor, which the cloud workspace does not have.

## Tools from the suggested list
- Rigify: ships with Blender, already listed in `CREDITS.md`.
- Mixamo: already used for private builds; raw files stay out of the public repository.
- Rokoko free mocap: already looked at (see `ROADMAP.md`); movement and gun clips only.
- Godot Skeleton3D: part of the engine, already used.

## Still missing
- No proven gun-handling skill exists among those found; ours records what we have learned so far.
- Good recorded motion for reload, draw, hit reactions and two-person contact. This limits quality more than any skill.
- Foot locking, enemy gun use and cover, contact shadows.
- A real-hardware frame rate.

## Plan
1. Use the new skills on the known gun faults (holster clipping, reload hand, support thumb), judged with renders.
2. Foot locking, so feet stop sliding.
3. Better motion for reload and hit reactions (Mixamo, private builds).
4. Step 2 of the yard (evidence, gate, ambush).
5. After each, drop any skill that did not help.

No paid services or API keys are needed by this plan.
