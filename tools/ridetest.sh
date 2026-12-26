#!/bin/bash
# How the light cycle turns its rider: speed, softness, houses, and the way a grip has chosen. Without a window.
cd "$(dirname "$0")/.."
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --xr-mode off --path app --script "$PWD/tools/ridetest.gd" 2>&1 | grep -E "FAHRT|SCRIPT|SHADER|at: .*(ridetest|lichtrenner)"
