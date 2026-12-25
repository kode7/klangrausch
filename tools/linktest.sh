#!/bin/bash
# What a module can link to the body, with a made-up one, without a headset or a window.
cd "$(dirname "$0")/.."
timeout 30 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/linktest.gd" 2>&1 | grep -E "LINKTEST|SCRIPT|at: .*linktest|WARNING: Modul"
