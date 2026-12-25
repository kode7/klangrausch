#!/bin/bash
# Packs app/modules into build/modules, with catalog. "tools/modules.sh serve" also hands them out on this computer,
# to the app and as a page at http://localhost:8750.
cd "$(dirname "$0")/.."
timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --script "$PWD/tools/pack_modules.gd" 2>&1 | grep -E "MODUL|SCRIPT|ERROR|at: "
T="${KR_TO:-build/modules}"; cp web/* "$T/"
V=$(sed -n 's/^config\/version="\(.*\)"/\1/p' app/project.godot); sed "s/{{VERSION}}/$V/g" web/index.html > "$T/index.html"
[ "${1:-}" = serve ] && exec python3 tools/serve_modules.py
exit 0
