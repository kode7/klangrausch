#!/bin/bash
# Packs app/modules into build/modules, with catalog. "tools/modules.sh serve" also hands them out on this computer.
cd "$(dirname "$0")/.."
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/pack_modules.gd" 2>&1 | grep -E "MODUL|SCRIPT|ERROR|at: "
[ "${1:-}" = serve ] && exec python3 tools/serve_modules.py
exit 0
