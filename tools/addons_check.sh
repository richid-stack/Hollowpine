#!/usr/bin/env bash
# Builds a throwaway Godot project with every add-on and makes each one do a job.
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
P="$PWD/build/addons_check"; LOG="$PWD/build/addons_logs"
rm -rf "$P" "$LOG"; mkdir -p "$P/addons" "$LOG"
cp -r tools/addons_check/. "$P/"
cp -r "$HOLLOWPINE_TOOLS/addons/." "$P/addons/"

# The editor rewrites project.godot, so a clean copy is restored before each step.
clean() { cp tools/addons_check/project.godot "$P/project.godot"; }

echo "== import assets (plugins off, so none loads before its files exist)"
sed -i '/^\[editor_plugins\]/,$d' "$P/project.godot"
for pass in 1 2; do timeout 600 "$GODOT" --headless --path "$P" --import > "$LOG/import$pass.log" 2>&1 || true; done

echo "== open the editor with every plugin switched on"
clean
timeout 300 "$GODOT" --headless --path "$P" --editor --quit-after 300 > "$LOG/editor.log" 2>&1 || true
clean
grep -cE "SCRIPT ERROR|Parse Error" "$LOG/editor.log" | sed 's/^/editor script errors: /' || true

echo "== run each add-on"
status=0
timeout 300 "$GODOT" --headless --path "$P" > "$LOG/run.log" 2>&1 || status=$?
grep -E "^(ADDON|  )" "$LOG/run.log" || true

echo "== test framework"
timeout 120 "$GODOT" --headless --path "$P" -s addons/gut/gut_cmdln.gd -gdir=res://test -gexit > "$LOG/gut.log" 2>&1 || status=$?
grep -E "Passing|Failing|All tests" "$LOG/gut.log" || true
grep -q "All tests passed" "$LOG/gut.log" || status=1
exit "$status"
