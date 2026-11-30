#!/usr/bin/env bash
# Builds build/win/Hollowpine.exe
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
mkdir -p build/win build/logs
"$GODOT" --headless --path game --export-release "Windows Desktop" ../build/win/Hollowpine.exe 2>&1 | tee build/logs/export.log
test -s build/win/Hollowpine.exe
