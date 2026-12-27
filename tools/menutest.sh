#!/bin/bash
# Clicks through the whole menu of the headset, and tests pointer, menu gesture and quitting. Runs on the Mac.
# The window has its own: tools/windowtest.sh
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot
BAD=$(timeout 30 $G --headless --path app --import 2>&1 | grep -A2 -E "SCRIPT ERROR|SHADER ERROR")
[ -n "$BAD" ] && { echo "$BAD"; exit 1; }
export HOME=$(mktemp -d); trap 'rm -rf "$HOME"' EXIT  # without the settings and playlists of whoever runs this
# KR_BLUR takes the focus from the window in the middle of every click.
for t in clicks lists shelf; do KR_BLUR=1 KR_AUDIUS="$PWD/tools/audius_probe.json" timeout 60 $G --headless --path app --xr-mode off --audio-driver Dummy -- --test-$t 2>&1 | grep -E "TEST|SCRIPT|at: _" | uniq -c | head -150 & done
for t in pointer menu quit opening hands notice; do KR_AUDIUS="$PWD/tools/audius_probe.json" timeout 40 $G --headless --path app --xr-mode off --audio-driver Dummy -- --test-$t 2>&1 | grep -E "TEST|SCRIPT|at: _|BEENDET" | head -60 & done
wait
