#!/bin/bash
# What the music does while the headset is off: the decision by itself, then the app with a made-up
# headset. Without a window and silent, needs ffmpeg.
cd "$(dirname "$0")/.."; export DIR=$(mktemp -d)
ffmpeg -v error -y -f lavfi -i "aevalsrc=exprs=0.5*exp(-14*mod(t\,0.5))*sin(2*PI*50*mod(t\,0.5))+0.12*sin(2*PI*440*t):s=48000:d=90" -ac 2 "$DIR/long.wav"
export HOME=$(mktemp -d); trap 'rm -rf "$HOME"' EXIT  # without the settings and playlists of whoever runs this
KR_INTRO=0 KR_AUDIUS="$PWD/tools/audius_probe.json" timeout 60 .tools/godot/Godot.app/Contents/MacOS/Godot --headless --path app --xr-mode off --audio-driver Dummy --script "$PWD/tools/offtest.gd" 2>&1 \
  | grep -E "ABSETZTEST|SCRIPT|at: .*\.gd"
END=${PIPESTATUS[0]}
[ "$END" -lt 124 ] || echo "ABSETZTEST FEHLER: abgebrochen mit Status $END"
rm -rf "$DIR"
