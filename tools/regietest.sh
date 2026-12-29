#!/bin/bash
# Does the next visual come when the music wants it? The real app without a window, with made-up pieces:
# one with a break and a drop, one without a single beat. Slow frames, busy hands, leaving. Needs ffmpeg. Silent.
cd "$(dirname "$0")/.."; T=$(mktemp -d); G=$PWD/.tools/godot/Godot.app/Contents/MacOS/Godot; jobs=()
run() { mkdir -p "$T/$1"; HOME=$T/$1 KR_INTRO=0 PIECES=$T PART=$1 timeout 50 "$G" --headless --path app --xr-mode off --audio-driver Dummy --script "$PWD/tools/regietest.gd" 2>&1 | grep -E "REGIETEST|SCRIPT|at: .*res://"; }
run paper
python3 -u -m http.server 0 --bind 127.0.0.1 -d "$T" > "$T/log" 2>&1 & SERVER=$!
until grep -q "port" "$T/log"; do sleep 0.1; done
export SITE=http://127.0.0.1:$(grep -o "port [0-9]*" "$T/log" | cut -d" " -f2)
# Started twice with the same settings the second one leaves, with other settings it stays.
app() { HOME=$T/$1 KR_QUIT_FILE=$T/ende KR_INTRO=0 KR_AUDIUS=$PWD/tools/audius_probe.json timeout "$2" "$G" --headless --path app --xr-mode off --audio-driver Dummy > "$T/$3" 2>&1; }
twice() {
  mkdir -p "$T/a" "$T/b"; app a 40 eins & until grep -q "^Godot" "$T/eins" 2>/dev/null; do sleep 0.2; done; sleep 4
  app b 40 drei & t0=$(date +%s); app a 20 zwei; t=$(($(date +%s) - t0)); sleep 2
  grep -q "läuft schon" "$T/zwei" && [ $t -lt 15 ] && echo "REGIETEST ok: Das zweite sagt es und beendet sich" || echo "REGIETEST FEHLER: Das zweite läuft mit ($t s)"
  grep -q "läuft schon\|BEENDET" "$T/eins" "$T/drei" && echo "REGIETEST FEHLER: Das erste oder das mit anderen Einstellungen ging auch" || echo "REGIETEST ok: Das erste bleibt, und eins mit anderen Einstellungen auch"
  t0=$(date +%s); touch "$T/ende"; wait
  [ $(($(date +%s) - t0)) -lt 3 ] && grep -q "BEENDET durch: Startskript" "$T/eins" && echo "REGIETEST ok: Das Startskript beendet sofort" || echo "REGIETEST FEHLER: Das Startskript beendet nicht sofort"
}
for part in tour drop peaks soft hasty quit; do run $part & jobs+=($!); done; twice & jobs+=($!)
wait "${jobs[@]}"; kill $SERVER; wait $SERVER 2>/dev/null; rm -rf "$T"
