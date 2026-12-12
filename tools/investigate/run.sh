#!/usr/bin/env bash
# Opens one thing from the internet on a GitHub machine and writes a plain-text report about it.
#   bash tools/investigate/run.sh <https url> <output folder>
# The downloaded file stays on the temporary machine and is never published; only the report is.
set -uo pipefail
URL="$1"; OUT="$2"
mkdir -p "$OUT"
WORK="$(mktemp -d)"
TARGET="$WORK/target"
REPORT="$OUT/report.md"
case "$URL" in https://*) ;; *) echo "Only https links are opened."; exit 2;; esac

{
  echo "# Investigation"
  echo
  echo "- Link: $URL"
  echo "- Opened: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$REPORT"

if ! curl -fL --retry 2 --max-time 1500 --max-filesize 2147483648 -o "$TARGET" "$URL" 2> "$WORK/curl.txt"; then
  { echo; echo "Download failed:"; echo '```'; tail -5 "$WORK/curl.txt"; echo '```'; } >> "$REPORT"
  exit 0
fi

{
  echo "- Size: $(stat -c %s "$TARGET") bytes"
  echo "- SHA-256: $(sha256sum "$TARGET" | cut -d' ' -f1)"
  echo "- Type: $(file -b "$TARGET")"
  echo
  echo "## Contents"
  echo '```'
  if unzip -tq "$TARGET" >/dev/null 2>&1; then unzip -l "$TARGET" | head -600 | cut -c1-300
  elif tar tf "$TARGET" >/dev/null 2>&1; then tar tf "$TARGET" | head -600 | cut -c1-300
  elif command -v 7z >/dev/null && 7z l "$TARGET" >/dev/null 2>&1; then 7z l "$TARGET" | head -600 | cut -c1-300
  else echo "(not an archive)"; fi
  echo '```'
} >> "$REPORT"

{
  echo
  echo "## REA summary"
  echo '```'
  if npx --prefix "${REA_DIR:-$HOME/rea}" rea inspect-artifact "$TARGET" --detail summary --evidence_output "$OUT/evidence.json" 2>&1 | head -200 | cut -c1-600; then :; fi
  echo '```'
  echo
  echo "## Readable strings (first 150 longer ones)"
  echo '```'
  if unzip -tq "$TARGET" >/dev/null 2>&1; then echo "(skipped: archive)"; else strings -n 16 "$TARGET" 2>/dev/null | head -150 | cut -c1-300; fi
  echo '```'
} >> "$REPORT"

# Keep the report small: nothing over 2 MB is published.
find "$OUT" -type f -size +2M -exec sh -c 'head -c 1500000 "$1" > "$1.cut" && mv "$1.cut" "$1"' _ {} \;
rm -rf "$WORK"
echo "Report written to $REPORT"
