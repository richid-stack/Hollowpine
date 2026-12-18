#!/usr/bin/env bash
# Writes the yard scene files (game/scenes/yard_night.tscn, yard_test.tscn) from the code in game/scripts/yard.gd that used to
# place every prop at the start of the game. After this the scenes are the thing to edit; run it again only to start them over.
set -euo pipefail
cd "$(dirname "$0")/.."
source tools/env.sh
mkdir -p build/logs
"$GODOT" --headless --path game --import > build/logs/import.log 2>&1
"$GODOT" --headless --path game -s res://tools/bake_yard.gd 2>&1 | tee build/logs/bake_yard.log | grep -v "^WARNING\|resources still in use\|^   at:" || true
grep -q "^BAKED" build/logs/bake_yard.log
