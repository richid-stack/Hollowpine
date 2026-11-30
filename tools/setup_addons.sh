#!/usr/bin/env bash
# Downloads pinned Godot add-ons into $HOLLOWPINE_TOOLS/addons/<folder>. Safe to run again.
set -euo pipefail
source "$(dirname "$0")/env.sh"
A="$HOLLOWPINE_TOOLS/addons"; DL="$HOLLOWPINE_TOOLS/downloads"; mkdir -p "$A" "$DL"
GH="https://github.com"

# release <folder> <url> <sha256>: a ready-built zip containing addons/<folder>
release() {
  [ -d "$A/$1" ] && return
  echo "== $1"
  curl -fsSL --retry 5 --retry-all-errors -o "$DL/$1.zip" "$2"
  echo "$3  $DL/$1.zip" | sha256sum -c --quiet -
  rm -rf "$DL/$1"; unzip -q "$DL/$1.zip" "addons/$1/*" -d "$DL/$1"
  mv "$DL/$1/addons/$1" "$A/$1"; rm -rf "$DL/$1" "$DL/$1.zip"
}
# source <folder> <owner/repo> <commit>: take addons/<folder> from an exact commit
source_addon() {
  [ -d "$A/$1" ] && return
  echo "== $1"
  rm -rf "$DL/$1"; git init -q "$DL/$1"
  git -C "$DL/$1" fetch -q --depth 1 "$GH/$2" "$3"
  GIT_LFS_SKIP_SMUDGE=1 git -C "$DL/$1" checkout -q FETCH_HEAD
  # keep the repository's licence file next to the add-on
  for licence in "$DL/$1"/LICENSE*; do
    [ -f "$licence" ] && cp -n "$licence" "$DL/$1/addons/$1/" 2>/dev/null || true
  done
  mv "$DL/$1/addons/$1" "$A/$1"; rm -rf "$DL/$1"
}

release limboai "$GH/limbonaut/limboai/releases/download/v1.8.1/limboai+v1.8.1.gdextension-4.6.zip" \
  0910411f8dbc0da8920f6c8bbbb6397c347cd9f2f193942468a702dfb11d5f0e
release nexus_resonance "$GH/undomick/godot-nexus-resonance/releases/download/v1.0.0/nexus_resonance-v1.0.0.zip" \
  bf09c8aa80441652e31a84f94e04b4d0722d72a0d6862df82109c754c8ce1eee
source_addon phantom_camera   ramokz/phantom-camera                    0094dde432696c7dad238bde971eb82b002d8d54
source_addon dialogue_manager nathanhoad/godot_dialogue_manager        bbf9d2a5f6a9eaa276310eea8b1379a936239d2e
source_addon proton_scatter   HungryProton/scatter                     7198cc00078ebde61307578137c3f35223c6e438
source_addon road-generator   TheDuckCow/godot-road-generator          7cbefde04e57a84499c5d8ba636c9cb4fd7d22c0
source_addon gevp             DAShoe1/Godot-Easy-Vehicle-Physics       c392257f54f6ca537dc10bc5badad0c060f18982
source_addon sky_3d           TokisanGames/Sky3D                       6e151bc3d941906643443b3751a1df545a08feda
source_addon debug_menu       godot-extended-libraries/godot-debug-menu 9d36ea23661d095198ff7fcfff2715172f73c983
source_addon gut              bitwes/Gut                               aeb5d4f3f7f0a6c9b5e178876d6c99b791fda605
# The scattering demo's textures come from Textures.com, whose terms do not allow passing them on.
rm -rf "$A/proton_scatter/demos"
echo "add-ons ready"
