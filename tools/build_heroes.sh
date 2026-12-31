#!/usr/bin/env bash
# Builds the selectable characters and the opponent from ready-made .fbx files (PRIVATE builds only: the files may not
# be shared).
#   HEROES_DIR=...   folder holding Joe.fbx, Swat_Guy.fbx and Adam.fbx (the opponent)
#   HEROES="foe:Adam"   optional: build only these
#   MIXAMO_DIR=...   optional: the same fighting moves the built-in man gets
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
: "${HEROES_DIR:?set HEROES_DIR to the folder with the character .fbx files}"
mkdir -p build/logs
extra=()
[ -z "${MIXAMO_DIR:-}" ] || extra+=(--mixamo "$MIXAMO_DIR")
HEROES="${HEROES:-joe:Joe swat:Swat_Guy foe:Adam}"
for pair in $HEROES; do
  id=${pair%%:*}; file="$HEROES_DIR/${pair##*:}.fbx"
  "$PY" -I tools/character/build.py --mpfb "$HOLLOWPINE_TOOLS/mpfb2" --mocap "$HOLLOWPINE_TOOLS/mocap" \
    --assets "$HOLLOWPINE_ASSETS" --out "game/assets/character/$id" --body "$file" ${extra[@]+"${extra[@]}"} \
    > "build/logs/hero_$id.log" 2>&1 || { tail -30 "build/logs/hero_$id.log"; exit 1; }
  grep -q "^EXPORT OK" "build/logs/hero_$id.log"
  echo "built $id"
done
# Each character's hands are a different size, so how they lie on the pistol is worked out for each one (about two minutes each).
"$GODOT" --headless --path game --import > build/logs/hero_import.log 2>&1 || true
for pair in $HEROES; do
  id=${pair%%:*}
  GRIP_MODEL="res://assets/character/$id/hero.glb" GRIP_OUT="res://assets/character/$id/pistol.grip.json" \
    "$GODOT" --headless --path game -s res://tools/grip_fit.gd > "build/logs/grip_$id.log" 2>&1 || true
  grep -q "^GRIP written" "build/logs/grip_$id.log" || { tail -30 "build/logs/grip_$id.log"; exit 1; }
  grep -E "^GRIP" "build/logs/grip_$id.log" | tail -6
done
