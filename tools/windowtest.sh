#!/bin/bash
# The app in a window, as somebody without a headset has it: mouse, keys, bar, four sizes. A window
# opens for about two minutes. Pictures: shots/window_*.png
# RM=gl_compatibility tries it with the renderer for old graphics cards.
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot
BAD=$(timeout 60 $G --headless --path app --import 2>&1 | grep -A2 -E "SCRIPT ERROR|SHADER ERROR")
[ -n "$BAD" ] && { echo "$BAD"; exit 1; }
mkdir -p shots
# Something with a length to jump about in, from this very machine.
PORT=${PORT:-8947}
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory app/demo >/dev/null 2>&1 &
SERVER=$!
trap 'kill $SERVER' EXIT
# Settings of its own, always fresh. The folder stays, for the shaders in it take long.
export HOME="$PWD/build/windowtest"; mkdir -p "$HOME"; find "$HOME" -name "klangrausch.cfg" -delete
KR_SONG="http://127.0.0.1:$PORT/klangrausch_demo.mp3" KR_UI=1 KR_INTRO=1 KR_AUDIUS="$PWD/tools/audius_probe.json" SHOT_DIR="$PWD/shots" \
	timeout 240 $G --path app --xr-mode off --rendering-method "${RM:-forward_plus}" --audio-driver Dummy --resolution 1280x800 --script "$PWD/tools/windowtest.gd" 2>&1 | grep -E "FENSTERTEST|SCRIPT|at: "
END=${PIPESTATUS[0]}
[ "$END" -lt 124 ] || echo "FENSTERTEST FEHLER: abgebrochen mit Status $END"
