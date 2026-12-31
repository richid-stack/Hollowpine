#!/usr/bin/env bash
# Plays the game on a virtual screen and records still pictures and a short tour video.
# Software rendering (no graphics card): checks appearance only, says nothing about speed.
#   bash tools/preview.sh [stills|movie|all|fightstills|fightgun|fight|area|areawalk|gunplay|city]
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

if [ "$WANT" = fightstills ]; then
  echo "== fight moves, picture by picture"
  # A slow machine may run out of time part-way: the strips are still made from the pictures that exist.
  play fightstills "${FIGHT_STILL_SIZE:-1280x720}" --fixed-fps 30 || echo "(fight pictures stopped early, using what was taken)"
  ls "$OUT"/fightstills/*.png > /dev/null 2>&1 || { echo "no fight pictures were taken"; exit 1; }
  cd "$OUT/fightstills"
  for move in jab cross straight heavy kick knockout; do
    ls ${move}_*.png > /dev/null 2>&1 || continue
    montage ${move}_*.png -tile 4x -geometry 640x360+2+2 -background '#101010' "$OUT/strip_${move}.jpg"
  done
  for f in game_*.png; do [ -f "$f" ] && convert "$f" -quality 92 "$OUT/${f%.png}.jpg"; done
  for label in $(ls clip_*_00.png 2>/dev/null | sed 's/_00\.png$//'); do  # HOLLOWPINE_CLIPS: one strip per recorded move
    montage ${label}_*.png -tile 4x -geometry 640x360+2+2 -background '#101010' "$OUT/strip_${label}.jpg"
  done
  ls fists_*.png > /dev/null 2>&1 && montage fists_*.png -tile 4x -geometry 640x360+2+2 -background '#101010' "$OUT/strip_fists.jpg" || true
  ls "$OUT"/*.jpg
fi
if [ "$WANT" = fightgun ]; then
  echo "== the pistol, picture by picture"
  HOLLOWPINE_LOADOUT="${HOLLOWPINE_LOADOUT:-full}" play fightgun "${GUN_STILL_SIZE:-1280x720}" --fixed-fps 30 || echo "(gun pictures stopped early, using what was taken)"
  ls "$OUT"/fightgun/*.png > /dev/null 2>&1 || { echo "no gun pictures were taken"; exit 1; }
  cd "$OUT/fightgun"
  for f in gun_*.png; do convert "$f" -quality 92 "$OUT/${f%.png}.jpg"; done
  for group in gun_1_gear gun_2_low gun_3_aim gun_4_fire gun_5_hit gun_6_reload gun_8_heavy; do
    ls ${group}_*.png > /dev/null 2>&1 && montage ${group}_*.png -tile 2x -geometry 960x540+2+2 -background '#101010' "$OUT/strip_${group}.jpg"
  done
  ls "$OUT"/gun_*.jpg "$OUT"/strip_gun_*.jpg 2>/dev/null
fi
if [ "$WANT" = fight ]; then
  echo "== recorded fight"
  HOLLOWPINE_FIGHT_SECONDS="${FIGHT_SECONDS:-30}" play fight "${MOVIE_SIZE:-960x540}" --write-movie "$OUT/fight/fight.avi" --fixed-fps "${MOVIE_FPS:-24}"
  grep -q "^FIGHT OK" build/logs/fight.log
  grep "^FIGHT" build/logs/fight.log
  ffmpeg -loglevel error -y -ss 0.5 -i "$OUT/fight/fight.avi" -c:a aac -b:a 160k -c:v libx264 -preset slow -crf 22 \
    -pix_fmt yuv420p -movflags +faststart "$OUT/fight.mp4"
  rm "$OUT/fight/fight.avi"
  ls -la "$OUT/fight.mp4"
fi

if [ "$WANT" = area ]; then
  echo "== chapter 1 yard at night"
  # HOLLOWPINE_ONLY=a5 keeps one picture (the shot names are in Director._area_shots)
  play areastills "${STILL_SIZE:-1600x900}" --fixed-fps 30
  grep -q "^STILLS OK" build/logs/areastills.log
  for f in "$OUT"/areastills/*.png; do convert "$f" -quality 92 "$OUT/$(basename "${f%.png}").jpg"; done
  ls "$OUT"/a*.jpg
fi

if [ "$WANT" = city ]; then
  echo "== the town and the drive"
  play city "${STILL_SIZE:-1280x720}" --fixed-fps 30
  grep -q "^STILLS OK" build/logs/city.log
  for f in "$OUT"/city/*.png; do convert "$f" -quality 92 "$OUT/$(basename "${f%.png}").jpg"; done
  ls "$OUT"/c*.jpg
fi

if [ "$WANT" = areawalk ]; then
  echo "== walk-in at the night yard, then the fight"
  # a bot walks the route from the gate (stopping at the patch and in the lane), the man wakes in the dark and the fight follows;
  # HOLLOWPINE_FIGHT_FINISH makes the clip end with the knockout. The picture and the sound (footsteps, ambience) are the game's own.
  HOLLOWPINE_FIGHT_SECONDS="${FIGHT_SECONDS:-48}" play areawalk "${MOVIE_SIZE:-960x540}" --write-movie "$OUT/areawalk/areawalk.avi" --fixed-fps "${MOVIE_FPS:-12}"
  grep -q "^FIGHT OK" build/logs/areawalk.log
  grep "^FIGHT" build/logs/areawalk.log
  ffmpeg -loglevel error -y -ss 0.5 -i "$OUT/areawalk/areawalk.avi" -c:a aac -b:a 160k -c:v libx264 -preset slow -crf 22 \
    -pix_fmt yuv420p -movflags +faststart "$OUT/areawalk.mp4"
  rm "$OUT/areawalk/areawalk.avi"
  ls -la "$OUT/areawalk.mp4"
fi

if [ "$WANT" = gunplay ]; then
  echo "== gunfight at the night yard"
  # a bot draws the pistol as the man comes out of the dark, shoots (chest, every third shot the head), reloads when the
  # magazine runs low and holsters when he is down; he wears a vest so that it takes enough shots to see the reload.
  # The picture and the sound (shots, casings, impacts) are the game's own. HOLLOWPINE_LOADOUT / HOLLOWPINE_ENEMY_LOADOUT change the kit.
  HOLLOWPINE_LOADOUT="${HOLLOWPINE_LOADOUT:-full}" HOLLOWPINE_ENEMY_LOADOUT="${HOLLOWPINE_ENEMY_LOADOUT:-vest}" \
    HOLLOWPINE_FIGHT_SECONDS="${FIGHT_SECONDS:-40}" play gunplay "${MOVIE_SIZE:-960x540}" --write-movie "$OUT/gunplay/gunplay.avi" --fixed-fps "${MOVIE_FPS:-12}"
  grep -q "^FIGHT OK" build/logs/gunplay.log
  grep "^GUNPLAY" build/logs/gunplay.log
  ffmpeg -loglevel error -y -ss 0.5 -i "$OUT/gunplay/gunplay.avi" -c:a aac -b:a 160k -c:v libx264 -preset slow -crf 22 \
    -pix_fmt yuv420p -movflags +faststart "$OUT/gunplay.mp4"
  rm "$OUT/gunplay/gunplay.avi"
  ls -la "$OUT/gunplay.mp4"
fi
