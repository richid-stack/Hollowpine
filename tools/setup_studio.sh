#!/usr/bin/env bash
# Studio extras on top of `setup.sh --extras`: material painting, motion capture,
# placeholder voice, lip sync and video pose tracking. Safe to run again.
set -euo pipefail
source "$(dirname "$0")/env.sh"
export PATH="$HOME/.local/bin:$PATH"
H="$HOLLOWPINE_TOOLS"; DL="$H/downloads"; mkdir -p "$DL"
GH="https://github.com"
MOCAP_COMMIT="09a07f54f3bbb58797325f009282d0b2048a2871"
# download <url> <destination> <sha256>
download() {
  if [ -f "$2" ] && echo "$3  $2" | sha256sum -c --quiet - 2>/dev/null; then return; fi
  curl -fsSL --retry 5 --retry-all-errors -o "$2" "$1"
  echo "$3  $2" | sha256sum -c --quiet -
}

echo "== Material Maker 1.8 (procedural materials)"
if [ ! -x "$H/material-maker/material_maker_1_8_linux/material_maker.x86_64" ]; then
  download "$GH/RodZill4/material-maker/releases/download/1.8/material_maker_1_8_linux.tar.gz" "$DL/mm.tar.gz" \
    8e8eb7050e75086cfafeb4ddc0b09c4fe117f529693e611d6fccca1651e913b3
  mkdir -p "$H/material-maker"; tar xzf "$DL/mm.tar.gz" -C "$H/material-maker"; rm "$DL/mm.tar.gz"
fi

echo "== Rhubarb 1.14.0 (lip sync)"
if [ ! -d "$H/rhubarb" ]; then
  download "$GH/DanielSWolf/rhubarb-lip-sync/releases/download/v1.14.0/Rhubarb-Lip-Sync-1.14.0-Linux.zip" "$DL/rhubarb.zip" \
    a9a9074862cff47b2d59b8bf399a678a3b0b74f9452ad6ad94cb292913dd8667
  unzip -oq "$DL/rhubarb.zip" -d "$H/rhubarb"; rm "$DL/rhubarb.zip"
fi

echo "== voice (Kokoro), video pose tracking (MediaPipe) and code checker (gdtoolkit)"
mkdir -p "$H/voice"
[ -x "$H/voice/venv/bin/python" ] || uv venv -q --clear -p 3.12 "$H/voice/venv"
VIRTUAL_ENV="$H/voice/venv" uv pip install -q kokoro-onnx==0.6.1 soundfile mediapipe==0.10.14 gdtoolkit==4.5.0
M="$GH/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0"
download "$M/kokoro-v1.0.int8.onnx" "$H/voice/kokoro-v1.0.int8.onnx" 6e742170d309016e5891a994e1ce1559c702a2ccd0075e67ef7157974f6406cb
download "$M/voices-v1.0.bin" "$H/voice/voices-v1.0.bin" bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d

echo "== CMU motion capture (selected clips)"
if [ ! -d "$H/mocap/.git" ]; then
  git clone -q --depth 1 --filter=blob:none --no-checkout "$GH/una-dinosauria/cmu-mocap" "$H/mocap"
fi
git -C "$H/mocap" sparse-checkout set --no-cone /READMEFIRST.txt /cmu-mocap-index-text.txt \
  /data/002/02_05.bvh /data/013/13_17.bvh /data/014/14_01.bvh /data/056/56_06.bvh /data/074/74_03.bvh
git -C "$H/mocap" fetch -q --depth 1 origin "$MOCAP_COMMIT"
git -C "$H/mocap" checkout -q "$MOCAP_COMMIT"
echo "== Blender add-ons"
# pinned <folder> <owner/repo> <commit>
pinned() {
  [ -d "$H/blender-addons/$1/.git" ] && return
  git init -q "$H/blender-addons/$1"
  git -C "$H/blender-addons/$1" fetch -q --depth 1 "$GH/$2" "$3"
  git -C "$H/blender-addons/$1" checkout -q FETCH_HEAD
}
pinned building-tools ranjian0/building_tools 0216534645b15b3f8aac0bd1d7e6674e2972b9b3
pinned expy-kit pKrime/Expy-Kit 3c4d5d7b8b9aa585e9e304f6b9ed35c2690238ae
echo "studio tools ready"
