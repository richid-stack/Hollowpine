#!/usr/bin/env bash
# CI only: opens packs from the owner's public asset library and writes a plain-text report of what is inside
# (file list with sizes; for .glb files also the skeleton and every animation clip with its length).
# The Claude workspace cannot download release files, so this runs on GitHub and the reports are read from a branch.
#   bash tools/library/probe.sh <output folder> <release tag>:<zip name> [<release tag>:<zip name> ...]
set -uo pipefail
OUT="${1:?output folder}"; shift
REPO="${LIBRARY_REPO:-richid-stack/Game-assets-new}"
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$OUT"
for spec in "$@"; do
  tag="${spec%%:*}"; zip="${spec#*:}"; name="${zip%.zip}"
  work="$(mktemp -d)"
  echo "== $tag / $zip"
  if ! gh release download "$tag" -R "$REPO" -p "$zip" -D "$work" --clobber; then
    echo "could not download $tag/$zip" > "$OUT/$name.txt"; rm -rf "$work"; continue
  fi
  mkdir -p "$work/x"
  unzip -q "$work/$zip" -d "$work/x" || echo "unzip reported problems for $zip"
  {
    echo "# $zip  ($(du -h "$work/$zip" | cut -f1) zipped, $(du -sh "$work/x" | cut -f1) unpacked)"
    echo
    echo "## Files"
    (cd "$work/x" && find . -type f -printf '%s\t%p\n' | sort -t$'\t' -k2 | awk -F'\t' '{printf "%8.2f MB  %s\n", $1/1e6, $2}')
    echo
    echo "## Licence and readme files"
    (cd "$work/x" && find . -type f \( -iname 'license*' -o -iname 'readme*' -o -iname '*.txt' \) -size -20k | head -8 | while read -r f; do echo "--- $f"; head -c 1500 "$f"; echo; done)
    echo
    echo "## glb contents"
    python3 -I "$HERE/glb_report.py" "$work/x" --clips
  } > "$OUT/$name.txt" 2>&1
  wc -l "$OUT/$name.txt"
  rm -rf "$work"
done
