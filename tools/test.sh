#!/usr/bin/env bash
# Plays the game without a screen and checks movement, collisions and the camera.
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
mkdir -p build/logs
"$GODOT" --headless --path game --import > build/logs/import.log 2>&1
timeout 600 "$GODOT" --headless --fixed-fps 60 --path game -s res://tests/test_movement.gd 2>&1 | tee build/logs/test.log
grep -q "^TESTS OK" build/logs/test.log
if grep -q "SCRIPT ERROR" build/logs/test.log; then echo "Script errors found"; exit 1; fi
