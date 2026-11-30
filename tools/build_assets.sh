#!/usr/bin/env bash
# Rebuilds every texture and model from code into game/assets/.
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
mkdir -p game/assets
"$PY" -I tools/assets/textures.py game/assets
"$PY" -I tools/assets/models.py game/assets
