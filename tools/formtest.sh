#!/bin/bash
# What loud, quiet and new parts of the music do to Trance, Fadenspiel and Funkenflug. Without a window.
cd "$(dirname "$0")/.."
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --xr-mode off --path app --script "$PWD/tools/formtest.gd" 2>&1 | grep -E "FORMTEST|SCRIPT|at: .*(formtest|trance|fadenspiel|funkenflug)"
