#!/usr/bin/env bash
# Plays the game on a virtual screen and records still pictures and a short tour video.
# Software rendering (no graphics card): checks appearance only, says nothing about speed.
#   bash tools/preview.sh [stills|movie|all]
#   HOLLOWPINE_ONLY=3_yard bash tools/preview.sh stills     one picture only
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
WANT="${1:-all}"
OUT="$PWD/build/previews"; mkdir -p "$OUT" build/logs
"$GODOT" --headless --path game --import > build/logs/import.log 2>&1

play() { # play <capture mode> <picture size> [more Godot options]
  local mode="$1" size="$2"; shift 2
  rm -rf "${OUT:?}/$mode"; mkdir -p "$OUT/$mode"
  HOLLOWPINE_CAPTURE="$mode" HOLLOWPINE_OUT="$OUT/$mode" HOLLOWPINE_SETTLE="${HOLLOWPINE_SETTLE:-24}" \
    timeout "${RENDER_LIMIT:-2400}" \
    xvfb-run -a -s "-screen 0 1920x1080x24" "$GODOT" --path game --rendering-driver vulkan \
    --audio-driver Dummy --resolution "$size" "$@" > "build/logs/$mode.log" 2>&1 \
    || { tail -30 "build/logs/$mode.log"; return 1; }
  if grep -qE "SCRIPT ERROR|SHADER ERROR" "build/logs/$mode.log"; then
    grep -A4 -E "SCRIPT ERROR|SHADER ERROR" "build/logs/$mode.log" | head -40; return 1
  fi
}

if [ "$WANT" = stills ] || [ "$WANT" = all ]; then
  echo "== still pictures"
  play stills "${STILL_SIZE:-1920x1080}" --fixed-fps 30
  grep -q "^STILLS OK" build/logs/stills.log
  for f in "$OUT"/stills/*.png; do convert "$f" -quality 92 "$OUT/$(basename "${f%.png}").jpg"; done
  ls "$OUT"/*.jpg
fi
if [ "$WANT" = movie ] || [ "$WANT" = all ]; then
  echo "== tour video"
  play movie "${MOVIE_SIZE:-960x540}" --write-movie "$OUT/movie/tour.avi" --fixed-fps "${MOVIE_FPS:-24}"
  grep -q "^TOUR OK" build/logs/movie.log
  grep "^TOUR step" build/logs/movie.log
  # the first second is left out: bounced light is still settling
  ffmpeg -loglevel error -y -ss 1.0 -i "$OUT/movie/tour.avi" -an -c:v libx264 -preset slow -crf 22 \
    -pix_fmt yuv420p -movflags +faststart "$OUT/tour.mp4"
  rm "$OUT/movie/tour.avi"
  ls -la "$OUT/tour.mp4"
fi
