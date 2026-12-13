#!/usr/bin/env bash
# Works out how both hands lie on the pistol and how each finger is bent (see game/tools/grip_fit.gd), about two minutes.
#   bash tools/fit_grip.sh            the real pistol model (game/assets/weapons/pistol.grip.json, not committed)
#   bash tools/fit_grip.sh stand-in   the plain stand-in pistol that public builds use (game/data/grip_pistol.json, committed)
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
"$GODOT" --headless --path game --import > /dev/null 2>&1 || true
if [ "${1:-}" = "stand-in" ]; then export GRIP_STAND_IN=1; fi
"$GODOT" --headless --path game -s res://tools/grip_fit.gd 2>&1 | grep -E "^GRIP|SCRIPT ERROR|Parse Error"
