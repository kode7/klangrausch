#!/bin/bash
# Hand gestures with made-up hands, without a headset.
cd "$(dirname "$0")/.."
timeout 30 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/gesturetest.gd" 2>&1 | grep -E "GESTENTEST|SCRIPT|at: "
