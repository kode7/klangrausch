#!/bin/bash
# Pictures of the menu in both looks, on the Mac: shots/ui_*.png
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot
BAD=$(timeout 30 $G --headless --path app --import 2>&1 | grep -A2 -E "SCRIPT ERROR|SHADER ERROR")
[ -n "$BAD" ] && { echo "$BAD"; exit 1; }
for i in 0 1; do
  ONLY=$i KR_UI=1 KR_AUDIUS="${KR_AUDIUS-$PWD/tools/audius_probe.json}" SHOT_DIR="$PWD/shots" timeout 40 $G --path app --xr-mode off --rendering-method forward_plus --audio-driver Dummy --resolution 1600x1000 -- --test-ui 2>&1 | grep -E "SCRIPT|ERROR|error|at:" | sort | uniq -c | head -20 &
done; wait
