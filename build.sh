#!/bin/bash
# Builds build/klangrausch.apk. With --install it also goes onto the connected Quest.
set -euo pipefail
cd "$(dirname "$0")"
R="$PWD"; T="$R/.tools"
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export ANDROID_HOME="$T/sdk" GRADLE_USER_HOME="$T/gradle-home"
GODOT="$T/godot/Godot.app/Contents/MacOS/Godot"
SRC="$T/godot/editor_data/export_templates/4.8.stable/android_source.zip"
mkdir -p build
[ -d app/addons/godotopenxrvendors ] || cp -R "$T/vendors/asset/addons/godotopenxrvendors" app/addons/

# Plugin AAR: one Java file, so plain javac instead of a second Gradle project.
W="$R/build/plugin"; rm -rf "$W"; mkdir -p "$W/classes" "$W/aar"
[ -f "$T/godot-classes.jar" ] || { unzip -qo "$SRC" libs/debug/godot-lib.template_debug.aar -d "$T/dl"
  unzip -p "$T/dl/libs/debug/godot-lib.template_debug.aar" classes.jar > "$T/godot-classes.jar"; }
"$JAVA_HOME/bin/javac" --release 17 -nowarn -cp "$ANDROID_HOME/platforms/android-36/android.jar:$T/godot-classes.jar" \
  -d "$W/classes" $(find android/src -name '*.java')
"$JAVA_HOME/bin/jar" cf "$W/aar/classes.jar" -C "$W/classes" .
cp android/AndroidManifest.xml "$W/aar/"; : > "$W/aar/R.txt"
rm -f app/addons/klangrausch_android/klangrausch_android.aar
(cd "$W/aar" && zip -qr "$R/app/addons/klangrausch_android/klangrausch_android.aar" .)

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
