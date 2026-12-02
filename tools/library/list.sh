#!/usr/bin/env bash
# CI only: lists what is in the owner's public asset library (the Releases of richid-stack/Game-assets-new)
# and copies its small catalogue files, so they can be read from the Claude workspace.
# Nothing big is downloaded here: the asset zips themselves stay in that repository.
#   bash tools/library/list.sh <output folder>
set -uo pipefail
OUT="${1:?output folder}"; REPO="${LIBRARY_REPO:-richid-stack/Game-assets-new}"
mkdir -p "$OUT/small"
gh api --paginate "repos/$REPO/releases?per_page=100" \
  -q '.[] | . as $r | .assets[] | [$r.tag_name, $r.draft, .name, .size, .download_count] | @tsv' > "$OUT/files.tsv"
gh api --paginate "repos/$REPO/releases?per_page=100" \
  -q '.[] | [.tag_name, .name, .draft, .prerelease, .published_at, (.assets | length)] | @tsv' > "$OUT/releases.tsv"
{
  echo "repo=$REPO"
  echo "releases=$(wc -l < "$OUT/releases.tsv")"
  echo "files=$(wc -l < "$OUT/files.tsv")"
  awk -F'\t' '{b+=$4} END {printf "total_gb=%.2f\n", b/1e9}' "$OUT/files.tsv"
  echo
  awk -F'\t' '{n[$1]++; b[$1]+=$4} END {for (t in n) printf "%s\t%d files\t%.2f GB\n", t, n[t], b[t]/1e9}' "$OUT/files.tsv" | sort
} > "$OUT/summary.txt"
cat "$OUT/summary.txt"
# catalogue, credits and per-source notes are small; zips are not
while IFS=$'\t' read -r tag draft name size _; do
  case "$name" in *.md|*.json|*.txt|*.csv|*.yml|*.yaml) ;; *) continue ;; esac
  [ "$size" -le 3000000 ] || continue
  mkdir -p "$OUT/small/$tag"
  gh release download "$tag" -R "$REPO" -p "$name" -D "$OUT/small/$tag" --clobber || echo "could not fetch $tag/$name"
done < <(head -400 "$OUT/files.tsv")
du -sh "$OUT"
