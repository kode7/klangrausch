#!/bin/bash
# Does the next visual come when the music wants it? The real app without a window, with made-up pieces:
# one with a break and a drop, one without a single beat. Slow frames, busy hands, leaving. Needs ffmpeg. Silent.
cd "$(dirname "$0")/.."; T=$(mktemp -d); G=$PWD/.tools/godot/Godot.app/Contents/MacOS/Godot; jobs=()
run() { mkdir -p "$T/$1"; HOME=$T/$1 KR_INTRO=0 PIECES=$T PART=$1 timeout 50 "$G" --headless --path app --xr-mode off --audio-driver Dummy --script "$PWD/tools/regietest.gd" 2>&1 | grep -E "REGIETEST|SCRIPT|at: .*res://"; }
run paper
python3 -u -m http.server 0 --bind 127.0.0.1 -d "$T" > "$T/log" 2>&1 & SERVER=$!
until grep -q "port" "$T/log"; do sleep 0.1; done
export SITE=http://127.0.0.1:$(grep -o "port [0-9]*" "$T/log" | cut -d" " -f2)
for part in drop peaks soft quit; do run $part & jobs+=($!); done
wait "${jobs[@]}"; kill $SERVER; wait $SERVER 2>/dev/null; rm -rf "$T"
