#!/usr/bin/env bash
# Plays the game without a screen and checks movement, collisions, the camera and the fight.
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
mkdir -p build/logs
"$GODOT" --headless --path game --import > build/logs/import.log 2>&1
timeout 600 "$GODOT" --headless --fixed-fps 60 --path game -s res://tests/test_movement.gd 2>&1 | tee build/logs/test.log
grep -q "^TESTS OK" build/logs/test.log
if grep -q "SCRIPT ERROR" build/logs/test.log; then echo "Script errors found"; exit 1; fi
timeout 900 "$GODOT" --headless --fixed-fps 60 --path game -s res://tests/test_fight.gd 2>&1 | tee build/logs/test_fight.log
grep -q "^TESTS OK" build/logs/test_fight.log
if grep -q "SCRIPT ERROR" build/logs/test_fight.log; then echo "Script errors found"; exit 1; fi
timeout 600 "$GODOT" --headless --fixed-fps 60 --path game -s res://tests/test_area.gd 2>&1 | tee build/logs/test_area.log
grep -q "^TESTS OK" build/logs/test_area.log
if grep -q "SCRIPT ERROR" build/logs/test_area.log; then echo "Script errors found"; exit 1; fi
timeout 600 "$GODOT" --headless --fixed-fps 60 --path game -s res://tests/test_firearm.gd 2>&1 | tee build/logs/test_firearm.log
grep -q "^TESTS OK" build/logs/test_firearm.log
if grep -q "SCRIPT ERROR" build/logs/test_firearm.log; then echo "Script errors found"; exit 1; fi
timeout 600 "$GODOT" --headless --fixed-fps 60 --path game -s res://tests/test_city.gd 2>&1 | tee build/logs/test_city.log
grep -q "^TESTS OK" build/logs/test_city.log
if grep -q "SCRIPT ERROR" build/logs/test_city.log; then echo "Script errors found"; exit 1; fi
timeout 600 "$GODOT" --headless --fixed-fps 60 --path game -s res://tests/test_touch.gd 2>&1 | tee build/logs/test_touch.log
grep -q "^TESTS OK" build/logs/test_touch.log
if grep -q "SCRIPT ERROR" build/logs/test_touch.log; then echo "Script errors found"; exit 1; fi
