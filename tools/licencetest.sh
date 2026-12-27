#!/bin/bash
# Which modules may be passed on, and what the player says about them. Without a window.
cd "$(dirname "$0")/.."
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/licencetest.gd" 2>&1 | grep -E "LIZENZTEST|SCRIPT|Parse|at: "
exit "${PIPESTATUS[0]}"
