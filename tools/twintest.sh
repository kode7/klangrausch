#!/bin/bash
# The mouse on display glasses such as those of XREAL, without glasses, a window or the real mouse.
cd "$(dirname "$0")/.."
timeout 30 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/twintest.gd" 2>&1 | grep -E "BRILLENTEST|SCRIPT|WARN|at: .*\.gd"
