#!/bin/bash
# How the light cycle turns its rider: speed, softness, houses, the way a grip has chosen, and the sun ahead when a drop falls. Without a window.
cd "$(dirname "$0")/.."
export KR_CHANCE=${KR_CHANCE:-0}
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --xr-mode off --path app --script "$PWD/tools/ridetest.gd" 2>&1 | grep -E "FAHRT|SCRIPT|SHADER|at: .*(ridetest|lichtrenner)"
