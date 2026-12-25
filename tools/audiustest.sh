#!/bin/bash
# Fetches lists from Audius and plays real tracks, silently. Runs on the Mac, needs ffmpeg and the net.
cd "$(dirname "$0")/.."
timeout 110 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --xr-mode off --audio-driver Dummy -- --test-audius 2>&1 | grep -E "AUDIUSTEST|Audius:|^    |SCRIPT|ERROR|at:"
echo "ffmpeg-Reste: $(pgrep -f 'ffmpeg.*api.audius.co' | wc -l | tr -d ' ')"
