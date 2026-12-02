#!/usr/bin/env bash
# CI only: opens packs from a GitHub release and writes a plain-text report of what is inside
# (file list with sizes, licence and readme text, .fbx origin and rig, .glb skeleton and clips).
# Only the report is published, never the files. The Claude workspace cannot download release files,
# so this runs on GitHub and the reports are read from a branch.
#   LIBRARY_REPO=owner/repo bash tools/library/probe.sh <output folder> <release tag>:<file or pattern> ...
# A pattern may use * (for example Annimate:*.fbx). Zip files are unpacked.
set -uo pipefail
OUT="${1:?output folder}"; shift
REPO="${LIBRARY_REPO:-richid-stack/Game-assets-new}"
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$OUT"
for spec in "$@"; do
  tag="${spec%%:*}"; pat="${spec#*:}"
  name="$(echo "$tag-$pat" | tr -c 'A-Za-z0-9._-' '_' | cut -c1-80)"
  work="$(mktemp -d)"; mkdir -p "$work/dl" "$work/x"
  echo "== $REPO $tag / $pat"
  if ! gh release download "$tag" -R "$REPO" -p "$pat" -D "$work/dl" --clobber; then
    echo "could not download $REPO $tag/$pat" > "$OUT/$name.txt"; rm -rf "$work"; continue
  fi
  for f in "$work"/dl/*; do
    case "$f" in
      *.crdownload|*.part) echo "skipping unfinished download $(basename "$f")" >> "$work/notes.txt" ;;
      *.zip) d="$work/x/$(basename "${f%.zip}")"; mkdir -p "$d"; unzip -q "$f" -d "$d" || echo "unzip problems: $(basename "$f")" >> "$work/notes.txt" ;;
      *) cp "$f" "$work/x/" ;;
    esac
  done
  {
    echo "# $REPO  $tag  $pat  ($(du -sh "$work/dl" | cut -f1) downloaded, $(du -sh "$work/x" | cut -f1) unpacked)"
    [ -f "$work/notes.txt" ] && cat "$work/notes.txt"
    echo
    echo "## Files ($(cd "$work/x" && find . -type f | wc -l) in all, first 300 shown)"
    (cd "$work/x" && find . -type f -printf '%s\t%p\n' | sort -t$'\t' -k2 | head -300 | awk -F'\t' '{printf "%8.2f MB  %s\n", $1/1e6, $2}')
    echo
    echo "## Licence and readme files"
    (cd "$work/x" && find . -type f \( -iname 'license*' -o -iname 'licence*' -o -iname 'readme*' -o -iname 'terms*' -o -iname '*.txt' -o -iname '*.md' \) -size -30k | head -12 | while read -r f; do echo "--- $f"; head -c 1800 "$f"; echo; done)
    echo
    echo "## fbx files"
    python3 -I "$HERE/fbx_report.py" "$work/x"
    echo
    echo "## glb contents"
    python3 -I "$HERE/glb_report.py" "$work/x" --clips
  } > "$OUT/$name.txt" 2>&1
  wc -l "$OUT/$name.txt"
  rm -rf "$work"
done
