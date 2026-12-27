#!/bin/bash
# From the window into the headset: the app starts a second one and leaves. Does the second one take
# over, instead of giving way to the first as any other second one does? Without a headset, so two
# windows open one after the other, for about 15 seconds.
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot
export HOME="$PWD/build/handovertest"; mkdir -p "$HOME"
HERE="$HOME/Library/Application Support/Godot/app_userdata/Klangrausch"; mkdir -p "$HERE"
printf '[fenster]\nlaut=0.1\nintro=true\n[hinweis]\ngelesen=true\n' > "$HERE/klangrausch.cfg"
export KR_QUIT_FILE="$HOME/quit" KR_BRILLE=off KR_INTRO=0 KR_AUDIUS="$PWD/tools/audius_probe.json"; rm -f "$KR_QUIT_FILE" "$HERE/weiter.json"
( sleep "${LONG:-16}"; touch "$KR_QUIT_FILE" ) &
OUT=$(timeout 90 $G --path app --xr-mode off --audio-driver Dummy --rendering-method forward_plus --script "$PWD/tools/handovertest.gd" 2>&1)
wait
bad=0
expect() { if [ "$2" = "$3" ]; then echo "UMSTIEG ok: $1"; else echo "UMSTIEG FEHLER: $1 ($2)"; bad=$((bad + 1)); fi; }
expect "Die erste geht" "$(grep -c 'BEENDET durch: Weiter in der Brille' <<< "$OUT")" 1
expect "Eine zweite startet" "$(grep -c '^Godot Engine' <<< "$OUT")" 2
expect "Sie hält die erste nicht für eine andere" "$(grep -c 'läuft schon' <<< "$OUT")" 0
expect "Sie läuft, bis man sie beendet" "$(grep -c 'BEENDET durch: Startskript' <<< "$OUT")" 1
expect "Sie hat genommen, was die erste ihr hinlegte" "$([ -e "$HERE/weiter.json" ] && echo liegt || echo weg)" weg
expect "Kein Fehler im Skript" "$(grep -c 'SCRIPT ERROR' <<< "$OUT")" 0
[ $bad = 0 ] || echo "$OUT" | grep -vE "WARNING|at: " | tail -30
exit $bad
