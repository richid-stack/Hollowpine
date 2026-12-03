#!/usr/bin/env bash
# Downloads the motion capture clips we use from a pinned copy of the CMU library.
#   bash tools/fetch_mocap.sh
set -euo pipefail
source "$(dirname "$0")/env.sh"
MOCAP_COMMIT="09a07f54f3bbb58797325f009282d0b2048a2871"
DEST="$HOLLOWPINE_TOOLS/mocap"
CLIPS=(
  014/14_01 014/14_02 014/14_03 015/15_13 077/77_18 086/86_06 090/90_18   # fighting, used in game (tools/character/combat.json)
  002/02_05 013/13_17 056/56_06 074/74_03                                  # fighting, kept for reference
  035/35_01 035/35_17 009/09_01 082/82_08             # walk, jog, sprint, idle
)
if [ ! -d "$DEST/.git" ]; then
  git clone -q --depth 1 --filter=blob:none --no-checkout https://github.com/una-dinosauria/cmu-mocap "$DEST"
fi
paths=(/READMEFIRST.txt /cmu-mocap-index-text.txt)
for c in "${CLIPS[@]}"; do paths+=("/data/$c.bvh"); done
git -C "$DEST" sparse-checkout set --no-cone "${paths[@]}"
git -C "$DEST" fetch -q --depth 1 origin "$MOCAP_COMMIT"
git -C "$DEST" checkout -q "$MOCAP_COMMIT"
for c in "${CLIPS[@]}"; do test -s "$DEST/data/$c.bvh"; done
echo "motion capture ready (${#CLIPS[@]} clips)"
