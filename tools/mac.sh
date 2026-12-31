#!/bin/bash
# Builds the app for this Mac: build/mac/Klangrausch.app. It is signed for nobody in particular, so
# another Mac would refuse it at first. ffmpeg comes from Homebrew. "--start" opens it right away.
set -euo pipefail
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot; APP=build/mac/Klangrausch.app
pgrep -qf "$PWD/$APP/" && { echo "Klangrausch läuft gerade, bitte erst beenden"; exit 1; }
rm -rf build/mac; mkdir -p build/mac
$G --headless --path app --export-release Mac "$PWD/$APP" > build/mac.log 2>&1 || { tail -20 build/mac.log; exit 1; }
grep -E "SCRIPT ERROR|SHADER ERROR" build/mac.log && exit 1
codesign --verify --deep "$APP"; du -sh "$APP" | cut -f1
[ -x /opt/homebrew/bin/ffmpeg ] || [ -x /usr/local/bin/ffmpeg ] || echo "Ohne ffmpeg gibt es weder Radio noch Audius: brew install ffmpeg"
[ "${1:-}" != --start ] || open "$APP"
