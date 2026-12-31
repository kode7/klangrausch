#!/bin/bash
# Does an update that breaks off half way leave the old version as it was? In a second, without a window. For the
# whole way with a finished package there is tools/updatetest.py.
cd "$(dirname "$0")/.."
export HOME=$(mktemp -d); trap 'rm -rf "$HOME"' EXIT
timeout 30 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/updatertest.gd" 2>&1 | grep -E "TAUSCHTEST|SCRIPT|at: .*\.gd"
