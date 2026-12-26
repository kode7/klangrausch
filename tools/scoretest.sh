#!/bin/bash
# Is the music written down correctly before it is heard? With a made-up piece whose every stroke is
# known: at once, as a track from the net (needs ffmpeg), and as a file nobody can look ahead in. Silent.
cd "$(dirname "$0")/.."; T=$(mktemp -d); jobs=()
run() { PIECE=$T/piece.wav PART=$1 timeout 50 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --audio-driver Dummy --script "$PWD/tools/scoretest.gd" 2>&1 | grep -E "SCORETEST|SCRIPT|at: .*(scoretest|audio|score|beat_clock)\.gd"; }
run paper; run break
python3 -u -m http.server 0 --bind 127.0.0.1 -d "$T" > "$T/log" 2>&1 & SERVER=$!
until grep -q "port" "$T/log"; do sleep 0.1; done
export SITE=http://127.0.0.1:$(grep -o "port [0-9]*" "$T/log" | cut -d" " -f2)
for part in net file; do run $part & jobs+=($!); done; wait "${jobs[@]}"; kill $SERVER; wait $SERVER 2>/dev/null; rm -rf "$T"
