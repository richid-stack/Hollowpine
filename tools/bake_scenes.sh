#!/usr/bin/env bash
# Writes the character scene files (game/scenes/pistol.tscn, fighter.tscn, player.tscn, enemy.tscn) from the code that used to make
# them each time the game started. After this the scenes are the thing to edit; run it again only to start them over.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
mkdir -p build/logs
"$GODOT" --headless --path game -s res://tools/bake_scenes.gd 2>&1 | tee build/logs/bake_scenes.log | grep -v "^WARNING\|resources still in use\|^   at:" || true
grep -q "^BAKED" build/logs/bake_scenes.log
