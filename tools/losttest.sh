#!/bin/bash
# Hands and controllers that get lost, the menu meanwhile, and the grip that must never turn the room
# one stands in. With made-up trackers, without a headset.
cd "$(dirname "$0")/.."
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --xr-mode off --audio-driver Dummy --script "$PWD/tools/losttest.gd" 2>&1 | grep -E "VERLUSTTEST|SCRIPT|at: "
