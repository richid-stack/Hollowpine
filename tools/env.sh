# Shared paths. Source this file; do not run it.
export HOLLOWPINE_TOOLS="${HOLLOWPINE_TOOLS:-$HOME/.hollowpine}"
export GODOT_VERSION="4.7.2"
export GODOT="$HOLLOWPINE_TOOLS/godot/Godot_v${GODOT_VERSION}-stable_linux.x86_64"
export PY="$HOLLOWPINE_TOOLS/venv/bin/python"
# Downloaded third-party assets (see tools/assets/sources.json).
export HOLLOWPINE_ASSETS="${HOLLOWPINE_ASSETS:-$HOME/.hollowpine-assets}"
# Keep uv's own Python inside the tools folder, so a restored CI cache still works.
export UV_PYTHON_INSTALL_DIR="$HOLLOWPINE_TOOLS/python"
export UV_PYTHON_PREFERENCE="only-managed"
