#!/bin/bash
# Models hand and arm of the listener anew: app/meshes/*.res. Needs python3 with numpy.
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
/usr/bin/python3 tools/make_body.py "$T" && timeout 40 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/make_body.gd" -- "$T" 2>&1 | grep -E "NETZ|SCRIPT|at: "
