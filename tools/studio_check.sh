#!/usr/bin/env bash
# Proves each studio tool produces real output. Results go to build/studio/.
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
H="$HOLLOWPINE_TOOLS"; OUT="$PWD/build/studio"; rm -rf "$OUT"; mkdir -p "$OUT/material"

echo "== animation"
"$PY" -I tools/anim/retarget.py "$H/mpfb2/src/mpfb" "$H/mocap/data/013/13_17.bvh" "$OUT/fighter.glb" | grep -E "RIG|MATCHED|WINDOW|EXPORT"
test -s "$OUT/fighter.glb"

echo "== material"
MM="$H/material-maker/material_maker_1_8_linux"
# Material Maker writes its maps but does not exit by itself, and can crash on a first run.
for attempt in 1 2 3; do
  (cd "$MM" && timeout 90 xvfb-run -a -s "-screen 0 1280x720x24" ./material_maker.x86_64 \
    --rendering-driver vulkan --audio-driver Dummy --export-material --target "Godot/Godot 4 Standard" \
    --size 512 -o "$OUT/material" "$MM/examples/bricks.ptex" > "$OUT/material.log" 2>&1) || true
  [ -s "$OUT/material/bricks_albedo.png" ] && [ -s "$OUT/material/bricks_orm.png" ] && break
done
test -s "$OUT/material/bricks_albedo.png"; test -s "$OUT/material/bricks_normal.png"; test -s "$OUT/material/bricks_orm.png"

echo "== voice and lip sync"
"$H/voice/venv/bin/python" -I tools/voice/say.py "$H/voice" "$OUT/line.wav" "You picked the wrong town to disappear someone in."
RHUBARB="$(find -L "$H/rhubarb" -type f -name rhubarb | head -1)"; test -x "$RHUBARB"
"$RHUBARB" -q -f tsv -o "$OUT/mouth.tsv" "$OUT/line.wav"
test -s "$OUT/mouth.tsv"

echo "== movement from a picture"
"$PY" -I tools/anim/render_frame.py "$OUT/fighter.glb" "$OUT/frame.png" | grep "RENDER OK"
"$H/voice/venv/bin/python" -I tools/anim/pose_check.py "$OUT/frame.png" "$OUT/pose.png"

echo "== Blender add-ons"
"$PY" -I tools/blender/addons_check.py "$H/blender-addons" "$OUT" | grep "BLENDER OK" | tee "$OUT/blender.txt"
test "$(wc -l < "$OUT/blender.txt")" -eq 5

echo "== code checker"
"$H/voice/venv/bin/gdlint" --version
echo "ALL STUDIO TOOLS OK"
