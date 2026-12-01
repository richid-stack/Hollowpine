#!/usr/bin/env bash
# Installs everything needed to build Hollowpine on Ubuntu 24.04
# (a GitHub runner or a fresh Claude workspace). Safe to run again.
#   bash tools/setup.sh            build tools
#   bash tools/setup.sh --extras   also the terrain plugin and human generator
set -euo pipefail
source "$(dirname "$0")/env.sh"
TERRAIN3D_VERSION="1.1.0"
MPFB_COMMIT="d9648f3257a0b9712281d466245f30d656250154"
SUDO=""; [ "$(id -u)" -ne 0 ] && SUDO="sudo"
fetch() { curl -fsSL --retry 5 --retry-all-errors -C - -o "$2" "$1"; }

echo "== system packages"
$SUDO apt-get update -qq
DEBIAN_FRONTEND=noninteractive $SUDO apt-get install -y -qq \
  xvfb mesa-vulkan-drivers libvulkan1 libgl1-mesa-dri ffmpeg imagemagick sox unzip curl git \
  libxi6 libxxf86vm1 libxfixes3 libxrender1 libsm6 libxkbcommon0 >/dev/null

mkdir -p "$HOLLOWPINE_TOOLS/downloads" "$HOLLOWPINE_TOOLS/godot"
TEMPLATES="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
DL="$HOLLOWPINE_TOOLS/downloads"
verify() { (cd "$DL" && grep -F "  $1" SHA512-SUMS.txt | sha512sum -c --quiet -); }

if [ ! -x "$GODOT" ] || [ ! -f "$TEMPLATES/windows_release_x86_64.exe" ]; then
  fetch "$BASE/SHA512-SUMS.txt" "$DL/SHA512-SUMS.txt"
fi
if [ ! -x "$GODOT" ]; then
  echo "== Godot $GODOT_VERSION"
  Z="Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
  fetch "$BASE/$Z" "$DL/$Z"; verify "$Z"
  unzip -oq "$DL/$Z" -d "$HOLLOWPINE_TOOLS/godot"; rm "$DL/$Z"
fi
if [ ! -f "$TEMPLATES/windows_release_x86_64.exe" ]; then
  echo "== Windows export templates"
  T="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"
  fetch "$BASE/$T" "$DL/$T"; verify "$T"
  mkdir -p "$TEMPLATES"
  unzip -oq -j "$DL/$T" templates/windows_release_x86_64.exe \
    templates/windows_release_x86_64_console.exe templates/version.txt -d "$TEMPLATES"
  rm "$DL/$T"
fi

echo "== Blender and Python tools"
export PATH="$HOME/.local/bin:$PATH"
command -v uv >/dev/null || python3 -m pip install -q --user --break-system-packages uv
[ -x "$PY" ] || uv venv -q --clear -p 3.13 "$HOLLOWPINE_TOOLS/venv"
VIRTUAL_ENV="$HOLLOWPINE_TOOLS/venv" uv pip install -q \
  bpy==5.3.0 numpy==2.5.5 pillow==13.0.0 scipy==1.18.1 opencv-python-headless==5.1.0.95 \
  scikit-image==0.26.0 trimesh==5.2.2 opensimplex==0.4.5.1

if [ "${1:-}" = "--extras" ]; then
  echo "== Terrain3D $TERRAIN3D_VERSION"
  if [ ! -d "$HOLLOWPINE_TOOLS/terrain3d/addons" ]; then
    fetch "https://github.com/TokisanGames/Terrain3D/releases/download/v${TERRAIN3D_VERSION}-stable/terrain3d_v${TERRAIN3D_VERSION}-stable.zip" "$DL/terrain3d.zip"
    unzip -oq "$DL/terrain3d.zip" -d "$HOLLOWPINE_TOOLS/terrain3d"; rm "$DL/terrain3d.zip"
  fi
  echo "== MPFB human generator"
  if [ ! -d "$HOLLOWPINE_TOOLS/mpfb2/.git" ]; then
    git init -q "$HOLLOWPINE_TOOLS/mpfb2"
    git -C "$HOLLOWPINE_TOOLS/mpfb2" fetch -q --depth 1 https://github.com/makehumancommunity/mpfb2 "$MPFB_COMMIT"
    GIT_LFS_SKIP_SMUDGE=1 git -C "$HOLLOWPINE_TOOLS/mpfb2" checkout -q FETCH_HEAD
  fi
  echo "== motion capture"
  bash "$(dirname "$0")/fetch_mocap.sh"
fi
echo "== check"
"$GODOT" --headless --version
"$PY" -I -c "import bpy; print('Blender', bpy.app.version_string)"
