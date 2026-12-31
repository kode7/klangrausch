#!/bin/bash
# Builds build/klangrausch.apk for the Quest. With --install it also goes onto the connected one.
set -euo pipefail
cd "$(dirname "$0")"
R="$PWD"; T="$R/.tools"
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export ANDROID_HOME="$T/sdk" GRADLE_USER_HOME="$T/gradle-home"
GODOT="$T/godot/Godot.app/Contents/MacOS/Godot"
mkdir -p build
[ -d app/addons/godotopenxrvendors ] || cp -R "$T/vendors/asset/addons/godotopenxrvendors" app/addons/

S="$T/godot/editor_data/editor_settings-4.8.tres"
grep -q "$ANDROID_HOME" "$S" 2>/dev/null || cat > "$S" <<X
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/java_sdk_path = "$JAVA_HOME"
export/android/android_sdk_path = "$ANDROID_HOME"
X
# Signed with the key that Godot has made on this Mac. It is no secret and vouches for nobody, but
# Android wants the same one for every update: a build from another computer needs uninstalling first.
export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$T/godot/editor_data/keystores/debug.keystore"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD=android
TPL=(); [ -d app/android/build ] || TPL=(--install-android-build-template)
"$GODOT" --headless --path app ${TPL[@]+"${TPL[@]}"} --export-release Quest "$R/build/klangrausch.apk"
ls -la build/klangrausch.apk
if [ "${1:-}" = --install ]; then
  "$ANDROID_HOME/platform-tools/adb" install -r build/klangrausch.apk
  "$ANDROID_HOME/platform-tools/adb" shell monkey -p org.klangrausch.app -c android.intent.category.LAUNCHER 1 >/dev/null
fi
