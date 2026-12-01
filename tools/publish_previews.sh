#!/usr/bin/env bash
# CI only: replaces the generated "ci-previews" branch with the latest pictures, video and logs.
# Publishes whatever exists, so a failed build still shows how far it got.
set -euo pipefail
: "${GH_TOKEN:?}" "${GITHUB_REPOSITORY:?}" "${GITHUB_SHA:?}"
cd "$(dirname "$0")/.."
OUT="$(mktemp -d)"
shopt -s nullglob
for f in build/previews/*.jpg build/previews/*.mp4 build/previews/character/*.jpg build/logs/*.log; do
  cp "$f" "$OUT/"
done
{
  echo "commit=$GITHUB_SHA"
  [ ! -f build/win/Hollowpine.exe ] || echo "windows_exe_bytes=$(stat -c %s build/win/Hollowpine.exe)"
} > "$OUT/summary.txt"
cd "$OUT"
git init -q -b ci-previews
git add .
git -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
  commit -qm "Previews for $GITHUB_SHA"
git push -qf "https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git" ci-previews
