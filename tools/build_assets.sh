#!/usr/bin/env bash
# Downloads third-party assets and builds everything generated into game/assets/.
#   REQUIRE_ASSETS=1   stop instead of falling back to plain stand-ins (used on GitHub)
#   SKIP_PREVIEWS=1    do not render the character check pictures (faster local runs)
#   MIXAMO_DIR=...     folder of Mixamo .fbx clips: the fighting moves are cut from them (private builds only)
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
mkdir -p game/assets build/previews build/logs "$HOLLOWPINE_ASSETS"

echo "== third-party assets"
if ! python3 -I tools/assets/fetch.py "$HOLLOWPINE_ASSETS" 2>&1 | tee build/logs/assets.log; then
  [ -z "${REQUIRE_ASSETS:-}" ] || exit 1
  echo "assets unavailable here: building plain stand-ins"
fi

echo "== character"
extra=()
[ -z "${REQUIRE_ASSETS:-}" ] || extra+=(--require-assets)
[ -n "${SKIP_PREVIEWS:-}" ] || extra+=(--previews build/previews/character)
[ -z "${MIXAMO_DIR:-}" ] || extra+=(--mixamo "$MIXAMO_DIR")
extra+=(--blend build/blend)  # the character as a real Blender file (build/blend/hero.blend)
"$PY" -I tools/character/build.py --mpfb "$HOLLOWPINE_TOOLS/mpfb2" --mocap "$HOLLOWPINE_TOOLS/mocap" \
  --assets "$HOLLOWPINE_ASSETS" --out game/assets/character ${extra[@]+"${extra[@]}"} \
  > build/logs/character.log 2>&1 || { tail -40 build/logs/character.log; exit 1; }
grep -E "^(ATTACHED|CHARACTER|IDLE|ANIMATION|EXPORT|BLEND|PREVIEWS)" build/logs/character.log
grep -q "^EXPORT OK" build/logs/character.log

echo "== surfaces and sky"
prepare=("$HOLLOWPINE_ASSETS" game/assets)
[ -z "${REQUIRE_ASSETS:-}" ] || prepare+=(--require)
"$PY" -I tools/assets/prepare.py "${prepare[@]}" 2>&1 | tee build/logs/surfaces.log

echo "== yard props"
"$PY" -I tools/assets/props.py game/assets/props > build/logs/props.log 2>&1 || { tail -30 build/logs/props.log; exit 1; }
# real (photo-scanned) models take the place of the plain prop of the same name; a missing download keeps the plain one
models=("$HOLLOWPINE_ASSETS" game/assets/props)
[ -z "${REQUIRE_ASSETS:-}" ] || models+=(--require)
"$PY" -I tools/assets/models.py "${models[@]}" > build/logs/models.log 2>&1 || { tail -30 build/logs/models.log; exit 1; }
grep "^MODELS OK" build/logs/models.log
grep -E "^PROP" build/logs/props.log
grep -q "^PROPS OK" build/logs/props.log
