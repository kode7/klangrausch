#!/bin/bash
# The app in a window, as somebody without a headset has it: mouse, keys, bar, files of one's own, four
# sizes. Needs ffmpeg. A window opens for about two minutes. Pictures: shots/window_*.png
# RM=gl_compatibility tries it with the renderer for old graphics cards. With names of steps, such as
# `windowtest.sh files window`, only those are tried.
cd "$(dirname "$0")/.."
G=.tools/godot/Godot.app/Contents/MacOS/Godot
BAD=$(timeout 60 $G --headless --path app --import 2>&1 | grep -A2 -E "SCRIPT ERROR|SHADER ERROR")
[ -n "$BAD" ] && { echo "$BAD"; exit 1; }
mkdir -p shots
# Something with a length to jump about in, from this very machine.
PORT=${PORT:-8947}
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory app/demo >/dev/null 2>&1 &
SERVER=$!
# Settings of its own, always fresh. The folder stays, for the shaders in it take long.
export HOME="$PWD/build/windowtest"; mkdir -p "$HOME"; find "$HOME" -name "klangrausch.cfg" -delete
export MUSIC=$(mktemp -d)
trap 'kill $SERVER; wait $SERVER 2>/dev/null; rm -rf "$MUSIC"' EXIT
# Files to be dropped: two with tags, one without, one that is no music, a note, and a set of 22 minutes.
mkdir "$MUSIC/Ordner"
song() { ffmpeg -v error -y -stream_loop -1 -i app/demo/klangrausch_demo.mp3 -t "$2" -map_metadata -1 "${@:3}" "$MUSIC/$1"; }
song "1 eins.mp3" 30 -c copy -metadata title="Über den Dächern" -metadata artist="Die Probe" -metadata album="Nachtfahrt" -metadata track="10/12" &
song "Ordner/2.flac" 45 -metadata title="Zweites Stück" -metadata artist="Björk & Söhne" -metadata album="Nachtfahrt" -metadata track="2/12" &
song "Ordner/3 ohne Namen.m4a" 40 &
song "set.mp3" 1320 -c copy -metadata title="Langes Set" &
echo "kein Ton" | tee "$MUSIC/Ordner/kaputt.mp3" > "$MUSIC/zettel.txt"
# A collection with a disc deep down, links that lead round in circles, kinds nobody plays, and lists old and new.
DEEP="$MUSIC/Sammlung/1/2/3/4/5/6/7/8/9/10"; mkdir -p "$DEEP/11/12" "$MUSIC/Listen"
touch "$MUSIC/Sammlung/Grün & Co.mp3" "$DEEP/ganz unten.ogg" "$DEEP/11/12/zu tief.mp3" "$MUSIC/Sammlung/1/alt.wma" "$MUSIC/Sammlung/1/Hülle.jpg" "$MUSIC/Sammlung/1/.versteckt.mp3"
ln -s ../.. "$MUSIC/Sammlung/1/2/im Kreis"; ln -s "$MUSIC/Sammlung" "$MUSIC/Sammlung/1/2/3/und noch einmal"; ln -s "$MUSIC/Ordner" "$MUSIC/Sammlung/9 verwiesen"
echo "../1 eins.mp3" > "$MUSIC/Sammlung/stimmt nicht mehr.m3u"
printf '#EXTM3U\r\n#EXTINF:30,Gr\xfcn\r\n..\\Sammlung\\Gr\xfcn & Co.mp3\r\n\r\nC:\\Musik\\weg.mp3\r\nhttp://radio.example/live.mp3\r\n../set.mp3\r\n' > "$MUSIC/Listen/von früher.m3u"
printf '\xef\xbb\xbf#EXTM3U\n../Ordner/2.flac\n../Sammlung/Gr%%C3%%BCn%%20%%26%%20Co.mp3\nfile://%s/set.mp3\n../Ordner/2.flac\n../Sammlung/1/alt.wma\n' "$MUSIC" > "$MUSIC/Listen/neu.m3u8"
# A module as somebody else would hand it on, and one that cannot be read.
export KR_OWN="$MUSIC/module/"; mkdir -p "$MUSIC/pack/wolke" "$KR_OWN"
for f in app/vorlage/*.txt; do sed -e 's/"ID"/"wolke"/; s/"NAME"/"Wolke"/; s/"AUTOR"/"Die Probe"/; s/"DATUM"/"2026-12-31"/' "$f" > "$MUSIC/pack/wolke/$(basename "$f" .txt)"; done
(cd "$MUSIC/pack"; zip -qr ../wolke.zip wolke); echo "kein ZIP" > "$MUSIC/kaputt.zip"
wait $(jobs -p | grep -v $SERVER)
ONLY="$*" KR_SONG="http://127.0.0.1:$PORT/klangrausch_demo.mp3" KR_UI=1 KR_INTRO=1 KR_AUDIUS="$PWD/tools/audius_probe.json" SHOT_DIR="$PWD/shots" \
	timeout 240 $G --path app --xr-mode off --rendering-method "${RM:-forward_plus}" --audio-driver Dummy --resolution 1280x800 --script "$PWD/tools/windowtest.gd" 2>&1 | grep -E "FENSTERTEST|SCRIPT|at: " | tee "$MUSIC/said"
END=${PIPESTATUS[0]}
[ "$END" -lt 124 ] || echo "FENSTERTEST FEHLER: abgebrochen mit Status $END"
! grep "SCRIPT ERROR" "$MUSIC/said" | grep -qv "Expected parameter name" || { echo "FENSTERTEST FEHLER: ein Schritt ist mittendrin abgebrochen"; exit 1; }
