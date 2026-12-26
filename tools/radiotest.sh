#!/bin/bash
# Plays every radio station for a few seconds, silently. Runs on the Mac, needs ffmpeg and the net.
cd "$(dirname "$0")/.."
for part in 0,1,2,3 4,5,6,7 8,9,10,11 12,13,14,15; do
  ONLY=$part timeout 100 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --xr-mode off --audio-driver Dummy -- --test-radio 2>&1 | grep -E "RADIOTEST|SCRIPT" &
done; wait
