#!/usr/bin/env bash
# Builds build/android/Hollowpine.apk for phones. Needs Java 17 and the Android SDK (GitHub's Ubuntu runners have
# both). The app is signed with a debug key made here: fine for testing on your own phone, not for a store.
set -euo pipefail
cd "$(dirname "$0")/.."; source tools/env.sh
TEMPLATES="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:?set ANDROID_HOME to the Android SDK}}"
JAVA="${JAVA_HOME_17_X64:-${JAVA_HOME:?set JAVA_HOME to a Java 17 JDK}}"
mkdir -p build/android build/logs "$HOLLOWPINE_TOOLS/android" "$HOLLOWPINE_TOOLS/downloads" "$TEMPLATES" "$HOME/.config/godot"

if [ ! -f "$TEMPLATES/android_release.apk" ]; then
  BASE="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable"
  T="Godot_v${GODOT_VERSION}-stable_export_templates.tpz"; DL="$HOLLOWPINE_TOOLS/downloads"
  for f in SHA512-SUMS.txt "$T"; do curl -fsSL --retry 5 --retry-all-errors -o "$DL/$f" "$BASE/$f"; done
  (cd "$DL" && grep -F "  $T" SHA512-SUMS.txt | sha512sum -c --quiet -)
  unzip -oq -j "$DL/$T" templates/android_debug.apk templates/android_release.apk -d "$TEMPLATES"
  rm "${DL:?}/${T:?}"
fi
KEY="$HOLLOWPINE_TOOLS/android/debug.keystore"
[ -f "$KEY" ] || "$JAVA/bin/keytool" -genkeypair -keystore "$KEY" -alias androiddebugkey -storepass android \
  -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US"
MINOR="${GODOT_VERSION%.*}"
cat > "$HOME/.config/godot/editor_settings-$MINOR.tres" <<CFG
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA"
export/android/android_sdk_path = "$SDK"
CFG
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$KEY" GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
"$GODOT" --headless --path game --export-debug "Android" ../build/android/Hollowpine.apk 2>&1 | tee build/logs/export_android.log
test -s build/android/Hollowpine.apk
ls -la build/android/Hollowpine.apk
