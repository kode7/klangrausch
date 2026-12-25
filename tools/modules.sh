#!/bin/bash
# Packs app/modules into build/modules, with catalog. "tools/modules.sh serve" also hands them out on this computer,
# to the app and as a page at http://localhost:8750.
cd "$(dirname "$0")/.."
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/pack_modules.gd" 2>&1 | grep -E "MODUL|SCRIPT|ERROR|at: "
cp web/* "${KR_TO:-build/modules}/"
[ "${1:-}" = serve ] && exec python3 tools/serve_modules.py
exit 0
