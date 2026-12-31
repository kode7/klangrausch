#!/bin/bash
# Does one track follow the other without a hole? Also jumps, a connection that breaks, loudness, own files,
# and what is done for the ears alone. With made-up pieces from a server of its own; needs ffmpeg. Silent.
cd "$(dirname "$0")/.."; export DIR=$(mktemp -d); jobs=()
make() { ffmpeg -v error -y -f lavfi -i "aevalsrc=exprs=$2:s=48000:d=$3" ${@:4} "$DIR/$1"; }
# Beats: a bass drum every 0.5 or 0.6 seconds, a tone to tell the pieces apart, and silence at the edges.
drum() { echo "0.5*exp(-14*mod(t\,$1))*sin(2*PI*(48*mod(t\,$1)+5*(1-exp(-35*mod(t\,$1)))))+0.12*sin(2*PI*$2*t)"; }
make one.wav "($(drum 0.5 440))*lt(t\,8.7)" 10 -ac 2 &
make two.wav "($(drum 0.6 1100))*gt(t\,1.2)" 40 -ac 2 &
make fades.wav "($(drum 0.5 440))*if(lt(t\,5)\,1\,exp(-(t-5)*0.9))" 11 -ac 2 &
make long.wav "$(drum 0.5 440)" 90 -ac 2 &
mkdir -p "$DIR/own/b/c"
make own/1.flac "$(drum 0.5 440)" 9 -ac 2 & make own/2.m4a "$(drum 0.6 1100)" 9 -ac 2 & make own/b/10.opus "$(drum 0.5 440)" 9 -ac 2 -b:a 96k &
# Two whose length can only be guessed, from how their first seconds are packed: one too short, one too long.
mkdir "$DIR/guess"; noise() { ffmpeg -v error -y -f lavfi -i "aevalsrc='if($2,0.5*(random(0)-0.5),0.12*sin(2*PI*440*t))':s=48000:d=$3" -q:a 2 -write_xing 0 -id3v2_version 0 "$DIR/guess/$1.mp3"; }
noise "1 zu kurz" "lt(t,12)" 50 & noise "2 zu lang" "gt(t,12)" 30 &
echo "kein Ton" > "$DIR/own/b/9.mp3"; touch "$DIR/own/b/bild.jpg"
for v in 9:loud -3:soft; do ffmpeg -v error -y -i app/demo/klangrausch_demo.mp3 -t 45 -af "volume=${v%:*}dB,alimiter=limit=0.95:level=0" -ac 2 -ar 48000 "$DIR/${v#*:}.wav" & done
wait
run() {  # each part with its own server, since one of them fails on purpose
  python3 -u tools/playertest.py "$DIR" > "$DIR/port.$1" & local server=$!
  until [ -s "$DIR/port.$1" ]; do sleep 0.1; done
  SITE=http://127.0.0.1:$(cat "$DIR/port.$1") PART=$1 timeout 55 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --audio-driver Dummy --script "$PWD/tools/playertest.gd" 2>&1 \
    | grep -E "PLAYERTEST|SCRIPT|at: .*\.gd"
  kill $server; wait $server 2>/dev/null
}
for part in ${@:-follow jump broken amiss level own guess ear opening}; do run $part & jobs+=($!); done; wait "${jobs[@]}"
rm -rf "$DIR"
