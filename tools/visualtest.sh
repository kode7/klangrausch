#!/bin/bash
# What single visuals do with the music and the hands, without a headset or a window.
cd "$(dirname "$0")/.."
export HOME=$(mktemp -d); trap 'rm -rf "$HOME"' EXIT  # without the settings and playlists of whoever runs this
export KR_CHANCE=${KR_CHANCE:-0}
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/visualtest.gd" 2>&1 | grep -E "VISUALTEST|SCRIPT|at: .*(visualtest|res:..modules)|WARNING: Modul" | tee "$HOME/said"
! grep -q "SCRIPT ERROR" "$HOME/said" || { echo "VISUALTEST FEHLER: ein Schritt ist mittendrin abgebrochen"; exit 1; }
