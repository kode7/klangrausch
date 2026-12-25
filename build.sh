#!/bin/bash
# Builds build/klangrausch.apk. With --install it also goes onto the connected Quest.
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
TPL=(); [ -d app/android/build ] || TPL=(--install-android-build-template)
"$GODOT" --headless --path app ${TPL[@]+"${TPL[@]}"} --export-debug Quest "$R/build/klangrausch.apk"
ls -la build/klangrausch.apk
if [ "${1:-}" = --install ]; then
  "$ANDROID_HOME/platform-tools/adb" install -r build/klangrausch.apk
  "$ANDROID_HOME/platform-tools/adb" shell monkey -p org.klangrausch.app -c android.intent.category.LAUNCHER 1 >/dev/null
fi
