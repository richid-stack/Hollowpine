#!/usr/bin/env bash
# Imports the project and renders a preview frame (software Vulkan, no GPU needed).
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
mkdir -p build/previews build/logs
"$GODOT" --headless --path game --import > build/logs/import.log 2>&1
FRAMES=8 SHOT="$PWD/build/previews/forest.png" timeout 900 \
  xvfb-run -a -s "-screen 0 1280x720x24" "$GODOT" --path game \
  --rendering-driver vulkan --audio-driver Dummy 2>&1 | tee build/logs/render.log
grep -q "RENDERED" build/logs/render.log
if grep -q "SCRIPT ERROR" build/logs/render.log; then echo "Script errors found"; exit 1; fi
convert build/previews/forest.png -quality 90 build/previews/forest.jpg
